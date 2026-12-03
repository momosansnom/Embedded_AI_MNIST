`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03.12.2026 15:28:16
// Design Name: 
// Module Name: dense_stream_ip_tb
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module tb_dense_stream_ip;

    // Adresses des registres (offsets en octets)
    localparam [4:0] R_CTRL   = 5'h00;   // bit0 = start, bit1 = raz des pointeurs
    localparam [4:0] R_NIN    = 5'h04;
    localparam [4:0] R_NOUT   = 5'h08;
    localparam [4:0] R_STATUS = 5'h0C;   // bit0 = busy, bit1 = done
    localparam [4:0] R_XDATA  = 5'h10;   // ecriture de x
    localparam [4:0] R_YDATA  = 5'h14;   // lecture de y

    //--------------------------------------------------------------------------
    // Signaux
    //--------------------------------------------------------------------------
    reg         aclk    = 1'b0;
    reg         aresetn = 1'b0;
    always #5 aclk = ~aclk;                       // 100 MHz

    reg  [4:0]  awaddr  = 0;  reg [2:0] awprot = 0;  reg awvalid = 0;  wire awready;
    reg  [31:0] wdata   = 0;  reg [3:0] wstrb = 4'hF; reg wvalid = 0;  wire wready;
    wire [1:0]  bresp;        wire bvalid;            reg bready = 0;
    reg  [4:0]  araddr  = 0;  reg [2:0] arprot = 0;  reg arvalid = 0;  wire arready;
    wire [31:0] rdata;        wire [1:0] rresp;       wire rvalid;      reg rready = 0;

    reg  [31:0] tdata   = 0;  reg tvalid = 0;  wire tready;  reg tlast = 0;

    //--------------------------------------------------------------------------
    // DUT
    //--------------------------------------------------------------------------
    dense_stream_ip dut (
        .s00_axi_aclk    (aclk),
        .s00_axi_aresetn (aresetn),
        .s00_axi_awaddr  (awaddr),
        .s00_axi_awprot  (awprot),
        .s00_axi_awvalid (awvalid),
        .s00_axi_awready (awready),
        .s00_axi_wdata   (wdata),
        .s00_axi_wstrb   (wstrb),
        .s00_axi_wvalid  (wvalid),
        .s00_axi_wready  (wready),
        .s00_axi_bresp   (bresp),
        .s00_axi_bvalid  (bvalid),
        .s00_axi_bready  (bready),
        .s00_axi_araddr  (araddr),
        .s00_axi_arprot  (arprot),
        .s00_axi_arvalid (arvalid),
        .s00_axi_arready (arready),
        .s00_axi_rdata   (rdata),
        .s00_axi_rresp   (rresp),
        .s00_axi_rvalid  (rvalid),
        .s00_axi_rready  (rready),

        .s00_axis_tdata  (tdata),
        .s00_axis_tvalid (tvalid),
        .s00_axis_tready (tready),
        .s00_axis_tlast  (tlast)
    );

    //--------------------------------------------------------------------------
    // Donnees de test (petits entiers)
    //--------------------------------------------------------------------------
    function integer xval(input integer k);
        begin xval = ((k * 7 + 3) % 11) - 5; end          // -5 .. 5
    endfunction

    function integer wval(input integer k, input integer j);
        begin wval = ((k * 5 + j * 3 + 1) % 9) - 4; end   // -4 .. 4
    endfunction

    // entier (|v| < 2^24) -> bits float32, exact
    function [31:0] i2f(input integer v);
        integer a, e;
        reg [31:0] mant;
        begin
            if (v == 0) begin
                i2f = 32'd0;
            end else begin
                a = (v < 0) ? -v : v;
                e = 31;
                while (!a[e]) e = e - 1;                  // position du bit de poids fort
                if (e > 23) mant = a >> (e - 23);
                else        mant = a << (23 - e);
                i2f = {(v < 0), 8'd127 + e[7:0], mant[22:0]};
            end
        end
    endfunction

    //--------------------------------------------------------------------------
    // Taches AXI-Lite
    //--------------------------------------------------------------------------
    task axi_write(input [4:0] addr, input [31:0] data);
        begin
            @(posedge aclk);
            awaddr <= addr;  awvalid <= 1'b1;
            wdata  <= data;  wstrb   <= 4'hF;  wvalid <= 1'b1;
            bready <= 1'b1;
            @(posedge aclk);
            while (!(awready && wready)) @(posedge aclk);   // adresse et donnee acceptees
            awvalid <= 1'b0;  wvalid <= 1'b0;
            @(posedge aclk);
            while (!bvalid) @(posedge aclk);                // reponse d'ecriture
            bready <= 1'b0;
        end
    endtask

    task axi_read(input [4:0] addr, output [31:0] data);
        begin
            @(posedge aclk);
            araddr <= addr;  arvalid <= 1'b1;  rready <= 1'b1;
            @(posedge aclk);
            while (!arready) @(posedge aclk);               // adresse acceptee
            arvalid <= 1'b0;
            @(posedge aclk);
            while (!rvalid) @(posedge aclk);                // donnee disponible
            data = rdata;
            rready <= 1'b0;
        end
    endtask

    //--------------------------------------------------------------------------
    // Envoi des poids sur le flux (comme le ferait l'AXI DMA)
    //--------------------------------------------------------------------------
    task stream_send(input integer n_in, input integer n_out);
        integer k, j;
        begin
            for (k = 0; k < n_in; k = k + 1) begin
                for (j = 0; j < n_out; j = j + 1) begin
                    tdata  <= i2f(wval(k, j));
                    tvalid <= 1'b1;
                    tlast  <= (k == n_in - 1) && (j == n_out - 1);
                    @(posedge aclk);
                    while (!tready) @(posedge aclk);        // transfert quand tvalid && tready
                end
            end
            tvalid <= 1'b0;
            tlast  <= 1'b0;
        end
    endtask

    //--------------------------------------------------------------------------
    // Un cas de test : charge x, lance le calcul, envoie W, relit y et compare
    //--------------------------------------------------------------------------
    integer    errors = 0;
    reg [31:0] rd;

    task run_case(input integer n_in, input integer n_out);
        integer k, j, exp_sum, bad;
        reg [31:0] got, exp_bits;
        time t_start;
        begin
            // 1. pointeurs a zero, puis x dans la memoire locale
            axi_write(R_CTRL, 32'd2);
            for (k = 0; k < n_in; k = k + 1)
                axi_write(R_XDATA, i2f(xval(k)));

            // 2. dimensions
            axi_write(R_NIN,  n_in);
            axi_write(R_NOUT, n_out);

            // 3. demarrage, puis poids sur le flux
            t_start = $time;
            axi_write(R_CTRL, 32'd1);
            stream_send(n_in, n_out);

            // 4. attendre le bit done
            rd = 32'd0;
            while (!rd[1]) axi_read(R_STATUS, rd);

            // 5. lire y et comparer avec le calcul en entiers
            bad = 0;
            for (j = 0; j < n_out; j = j + 1) begin
                exp_sum = 0;
                for (k = 0; k < n_in; k = k + 1)
                    exp_sum = exp_sum + xval(k) * wval(k, j);
                exp_bits = i2f(exp_sum);

                axi_read(R_YDATA, got);
                if (got !== exp_bits) begin
                    bad = bad + 1;
                    $display("  [FAIL] y[%0d] attendu=%h obtenu=%h", j, exp_bits, got);
                end
            end
            errors = errors + bad;
            $display("[%s] n_in=%0d n_out=%0d  (%0t depuis le start)",
                     bad == 0 ? " OK " : "FAIL", n_in, n_out, $time - t_start);
        end
    endtask

    //--------------------------------------------------------------------------
    // Sequence de test
    //--------------------------------------------------------------------------
    initial begin
        repeat (10) @(posedge aclk);
        aresetn <= 1'b1;
        repeat (5) @(posedge aclk);

        $display("==================================================");
        $display(" Testbench dense_stream_ip");
        $display("==================================================");

        run_case(16, 10);     // n_out = 10 : cas de la derniere couche du reseau
        run_case( 8, 40);
        run_case( 1,  5);
        run_case(32, 10);
        run_case(20, 64);
        run_case(16, 10);     // relance : l'IP doit se reinitialiser seule

        $display("==================================================");
        if (errors == 0) $display(" RESULTAT : TOUS LES TESTS SONT PASSES");
        else             $display(" RESULTAT : %0d ERREUR(S)", errors);
        $display("==================================================");
        #100;
        $finish;
    end

    // chien de garde : evite une simulation bloquee
    initial begin
        #20000000;
        $display("TIMEOUT : simulation bloquee");
        $finish;
    end

endmodule
