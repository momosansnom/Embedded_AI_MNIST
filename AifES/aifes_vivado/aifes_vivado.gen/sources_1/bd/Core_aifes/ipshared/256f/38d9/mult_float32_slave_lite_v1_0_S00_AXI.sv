// =============================================================================
// mult_float32_slave_lite_v1_0_S00_AXI.sv  -  VERSION MAC FLOTTANT
// Meme nom de module et memes ports que l'original : le top mult_float32.v
// ne change pas.
//
//     ACC <= ACC + (A * B)        (float32 IEEE-754, simple precision)
//
// Chemin de donnees :
//
//   reg_a ──┐
//           ├─> [floating_point_0 : MULTIPLY] ──> produit ──┐
//   wdata ──┘        (lance par l'ecriture de B)            ├─> [floating_point_1 : ADD] ──> acc
//                                                    acc ───┘
//
// Carte des registres :
//   0x0  A       (RW) operande A
//   0x4  B       (RW) operande B. UNE ECRITURE LANCE  ACC += A*B
//   0x8  ACC     (RW) accumulateur. Ecrire 0 pour remettre a zero (ou une
//                     valeur initiale). La lecture attend la fin du calcul.
//   0xC  STATUS  (R)  bit0 = busy, bits[31:16] = nb de MAC depuis le dernier
//                     ecrit de ACC (utile pour deboguer)
//
// Pendant un calcul (busy = 1), les nouvelles ecritures sont mises en attente
// par le materiel (backpressure AXI) : le logiciel n'a rien a surveiller.
// =============================================================================
`timescale 1ns / 1ps

module mult_float32_slave_lite_v1_0_S00_AXI #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 4
) (
    input  wire                                S_AXI_ACLK,
    input  wire                                S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]       S_AXI_AWADDR,
    input  wire [2:0]                          S_AXI_AWPROT,
    input  wire                                S_AXI_AWVALID,
    output wire                                S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0]       S_AXI_WDATA,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0]   S_AXI_WSTRB,
    input  wire                                S_AXI_WVALID,
    output wire                                S_AXI_WREADY,
    output wire [1:0]                          S_AXI_BRESP,
    output reg                                 S_AXI_BVALID,
    input  wire                                S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]       S_AXI_ARADDR,
    input  wire [2:0]                          S_AXI_ARPROT,
    input  wire                                S_AXI_ARVALID,
    output wire                                S_AXI_ARREADY,
    output reg  [C_S_AXI_DATA_WIDTH-1:0]       S_AXI_RDATA,
    output wire [1:0]                          S_AXI_RRESP,
    output reg                                 S_AXI_RVALID,
    input  wire                                S_AXI_RREADY
);

    localparam logic [1:0] R_A = 2'd0, R_B = 2'd1, R_ACC = 2'd2, R_STATUS = 2'd3;

    // -------------------------------------------------------------------------
    // Registres utilisateur
    // -------------------------------------------------------------------------
    logic [31:0] reg_a, reg_b, acc;
    logic [15:0] mac_count;
    logic        busy;

    function automatic logic [31:0] apply_strb(input logic [31:0] old_v,
                                               input logic [31:0] new_v,
                                               input logic [3:0]  strb);
        logic [31:0] r;
        for (int i = 0; i < 4; i++)
            r[8*i +: 8] = strb[i] ? new_v[8*i +: 8] : old_v[8*i +: 8];
        return r;
    endfunction

    // =========================================================================
    // ETAPE 1 : canal d'ecriture AXI4-Lite
    // AW (adresse) et W (donnee) sont memorises separement ; l'ecriture n'est
    // appliquee (wr_en) que lorsque les deux sont la ET que le MAC est libre.
    // Tant que wr_en = 0, AWREADY/WREADY restent bas : le CPU patiente.
    // =========================================================================
    logic        aw_full, w_full;
    logic [1:0]  wr_idx;
    logic [31:0] wdata_q;
    logic [3:0]  wstrb_q;
    logic        wr_en, start;

    assign S_AXI_AWREADY = !aw_full;
    assign S_AXI_WREADY  = !w_full;
    assign S_AXI_BRESP   = 2'b00;
    assign wr_en         = aw_full && w_full && !S_AXI_BVALID && !busy;
    assign start         = wr_en && (wr_idx == R_B);   // ecriture de B = lancement

    always_ff @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            aw_full      <= 1'b0;
            w_full       <= 1'b0;
            wr_idx       <= '0;
            wdata_q      <= '0;
            wstrb_q      <= '0;
            S_AXI_BVALID <= 1'b0;
        end else begin
            if (S_AXI_AWVALID && S_AXI_AWREADY) begin
                wr_idx  <= S_AXI_AWADDR[3:2];
                aw_full <= 1'b1;
            end
            if (S_AXI_WVALID && S_AXI_WREADY) begin
                wdata_q <= S_AXI_WDATA;
                wstrb_q <= S_AXI_WSTRB;
                w_full  <= 1'b1;
            end
            if (wr_en) begin
                aw_full      <= 1'b0;
                w_full       <= 1'b0;
                S_AXI_BVALID <= 1'b1;
            end else if (S_AXI_BVALID && S_AXI_BREADY) begin
                S_AXI_BVALID <= 1'b0;
            end
        end
    end

    // =========================================================================
    // ETAPE 2 : multiplication  produit = A * B
    // tvalid ne vaut 1 que pendant UN cycle (start) => un seul calcul.
    // =========================================================================
    logic [31:0] b_operand;
    logic        mult_valid;
    logic [31:0] mult_result;

    assign b_operand = apply_strb(reg_b, wdata_q, wstrb_q);

    floating_point_0 u_mult (                      // IP Floating-Point : Multiply
        .aclk                 (S_AXI_ACLK),
        .s_axis_a_tvalid      (start),
        .s_axis_a_tdata       (reg_a),
        .s_axis_b_tvalid      (start),
        .s_axis_b_tdata       (b_operand),
        .m_axis_result_tvalid (mult_valid),
        .m_axis_result_tdata  (mult_result)
    );

    // =========================================================================
    // ETAPE 3 : addition  somme = acc + produit
    // Lancee automatiquement quand le produit sort du multiplieur.
    // =========================================================================
    logic        add_valid;
    logic [31:0] add_result;

    floating_point_1 u_add (                       // IP Floating-Point : Add
        .aclk                 (S_AXI_ACLK),
        .s_axis_a_tvalid      (mult_valid),
        .s_axis_a_tdata       (acc),
        .s_axis_b_tvalid      (mult_valid),
        .s_axis_b_tdata       (mult_result),
        .m_axis_result_tvalid (add_valid),
        .m_axis_result_tdata  (add_result)
    );

    // =========================================================================
    // ETAPE 4 : registres + accumulateur
    // busy monte au lancement et retombe quand la somme est rangee dans acc.
    // Comme les ecritures sont bloquees pendant busy, acc ne peut pas changer
    // entre l'entree et la sortie de l'additionneur.
    // =========================================================================
    always_ff @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            reg_a     <= '0;
            reg_b     <= '0;
            acc       <= '0;
            mac_count <= '0;
            busy      <= 1'b0;
        end else begin
            if (wr_en) begin
                case (wr_idx)
                    R_A:   reg_a <= apply_strb(reg_a, wdata_q, wstrb_q);
                    R_B:   reg_b <= b_operand;
                    R_ACC: begin
                        acc       <= apply_strb(acc, wdata_q, wstrb_q);
                        mac_count <= '0;
                    end
                    default: ;
                endcase
            end
            if (start) busy <= 1'b1;
            if (add_valid) begin
                acc       <= add_result;
                mac_count <= mac_count + 1'b1;
                busy      <= 1'b0;
            end
        end
    end

    // =========================================================================
    // ETAPE 5 : canal de lecture
    // Une lecture de ACC pendant un calcul (ou si une ecriture de B attend)
    // est mise en attente jusqu'a ce que la somme soit disponible.
    // =========================================================================
    logic r_pending, acc_not_ready;

    assign acc_not_ready = busy || start || (aw_full && wr_idx == R_B);
    assign S_AXI_ARREADY = !S_AXI_RVALID && !r_pending;
    assign S_AXI_RRESP   = 2'b00;

    always_ff @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_RVALID <= 1'b0;
            S_AXI_RDATA  <= '0;
            r_pending    <= 1'b0;
        end else if (r_pending) begin
            if (!acc_not_ready) begin
                r_pending    <= 1'b0;
                S_AXI_RVALID <= 1'b1;
                S_AXI_RDATA  <= acc;
            end
        end else if (S_AXI_ARVALID && S_AXI_ARREADY) begin
            case (S_AXI_ARADDR[3:2])
                R_A:      begin S_AXI_RVALID <= 1'b1; S_AXI_RDATA <= reg_a; end
                R_B:      begin S_AXI_RVALID <= 1'b1; S_AXI_RDATA <= reg_b; end
                R_STATUS: begin S_AXI_RVALID <= 1'b1; S_AXI_RDATA <= {mac_count, 15'd0, busy}; end
                R_ACC: begin
                    if (acc_not_ready) r_pending <= 1'b1;
                    else begin S_AXI_RVALID <= 1'b1; S_AXI_RDATA <= acc; end
                end
            endcase
        end else if (S_AXI_RVALID && S_AXI_RREADY) begin
            S_AXI_RVALID <= 1'b0;
        end
    end

endmodule
