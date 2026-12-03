
`timescale 1 ns / 1 ps

	module dense_stream_ip_slave_lite_v1_0_S00_AXI #
	(
		// Users to add parameters here

		// User parameters ends
		// Do not modify the parameters beyond this line

		// Width of S_AXI data bus
		parameter integer C_S_AXI_DATA_WIDTH	= 32,
		// Width of S_AXI address bus
		parameter integer C_S_AXI_ADDR_WIDTH	= 5
	)
	(
		// Users to add ports here
        input  wire [31:0] S_AXIS_TDATA,
        input  wire        S_AXIS_TVALID,
        output wire        S_AXIS_TREADY,
        input  wire        S_AXIS_TLAST,
		// User ports ends
		// Do not modify the ports beyond this line

		// Global Clock Signal
		input wire  S_AXI_ACLK,
		// Global Reset Signal. This Signal is Active LOW
		input wire  S_AXI_ARESETN,
		// Write address (issued by master, acceped by Slave)
		input wire [C_S_AXI_ADDR_WIDTH-1 : 0] S_AXI_AWADDR,
		// Write channel Protection type. This signal indicates the
    		// privilege and security level of the transaction, and whether
    		// the transaction is a data access or an instruction access.
		input wire [2 : 0] S_AXI_AWPROT,
		// Write address valid. This signal indicates that the master signaling
    		// valid write address and control information.
		input wire  S_AXI_AWVALID,
		// Write address ready. This signal indicates that the slave is ready
    		// to accept an address and associated control signals.
		output wire  S_AXI_AWREADY,
		// Write data (issued by master, acceped by Slave) 
		input wire [C_S_AXI_DATA_WIDTH-1 : 0] S_AXI_WDATA,
		// Write strobes. This signal indicates which byte lanes hold
    		// valid data. There is one write strobe bit for each eight
    		// bits of the write data bus.    
		input wire [(C_S_AXI_DATA_WIDTH/8)-1 : 0] S_AXI_WSTRB,
		// Write valid. This signal indicates that valid write
    		// data and strobes are available.
		input wire  S_AXI_WVALID,
		// Write ready. This signal indicates that the slave
    		// can accept the write data.
		output wire  S_AXI_WREADY,
		// Write response. This signal indicates the status
    		// of the write transaction.
		output wire [1 : 0] S_AXI_BRESP,
		// Write response valid. This signal indicates that the channel
    		// is signaling a valid write response.
		output wire  S_AXI_BVALID,
		// Response ready. This signal indicates that the master
    		// can accept a write response.
		input wire  S_AXI_BREADY,
		// Read address (issued by master, acceped by Slave)
		input wire [C_S_AXI_ADDR_WIDTH-1 : 0] S_AXI_ARADDR,
		// Protection type. This signal indicates the privilege
    		// and security level of the transaction, and whether the
    		// transaction is a data access or an instruction access.
		input wire [2 : 0] S_AXI_ARPROT,
		// Read address valid. This signal indicates that the channel
    		// is signaling valid read address and control information.
		input wire  S_AXI_ARVALID,
		// Read address ready. This signal indicates that the slave is
    		// ready to accept an address and associated control signals.
		output wire  S_AXI_ARREADY,
		// Read data (issued by slave)
		output wire [C_S_AXI_DATA_WIDTH-1 : 0] S_AXI_RDATA,
		// Read response. This signal indicates the status of the
    		// read transfer.
		output wire [1 : 0] S_AXI_RRESP,
		// Read valid. This signal indicates that the channel is
    		// signaling the required read data.
		output wire  S_AXI_RVALID,
		// Read ready. This signal indicates that the master can
    		// accept the read data and response information.
		input wire  S_AXI_RREADY
	);

	// AXI4LITE signals
	reg [C_S_AXI_ADDR_WIDTH-1 : 0] 	axi_awaddr;
	reg  	axi_awready;
	reg  	axi_wready;
	reg [1 : 0] 	axi_bresp;
	reg  	axi_bvalid;
	reg [C_S_AXI_ADDR_WIDTH-1 : 0] 	axi_araddr;
	reg  	axi_arready;
	reg [1 : 0] 	axi_rresp;
	reg  	axi_rvalid;

	// Example-specific design signals
	// local parameter for addressing 32 bit / 64 bit C_S_AXI_DATA_WIDTH
	// ADDR_LSB is used for addressing 32/64 bit registers/memories
	// ADDR_LSB = 2 for 32 bits (n downto 2)
	// ADDR_LSB = 3 for 64 bits (n downto 3)
	localparam integer ADDR_LSB = (C_S_AXI_DATA_WIDTH/32) + 1;
	localparam integer OPT_MEM_ADDR_BITS = 2;
	//----------------------------------------------
	//-- Signals for user logic register space example
	//------------------------------------------------
	//-- Number of Slave Registers 8
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg0;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg1;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg2;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg3;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg4;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg5;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg6;
	reg [C_S_AXI_DATA_WIDTH-1:0]	slv_reg7;
	
    reg        busy, done;      // états de l'IP (lus via STATUS)
	reg [31:0] y_rdata;         // sortie de la mémoire y (lue via YDATA)
	
	integer	 byte_index;
    
	// I/O Connections assignments

	assign S_AXI_AWREADY	= axi_awready;
	assign S_AXI_WREADY	= axi_wready;
	assign S_AXI_BRESP	= axi_bresp;
	assign S_AXI_BVALID	= axi_bvalid;
	assign S_AXI_ARREADY	= axi_arready;
	assign S_AXI_RRESP	= axi_rresp;
	assign S_AXI_RVALID	= axi_rvalid;
	 //state machine varibles 
	 reg [1:0] state_write;
	 reg [1:0] state_read;
	 //State machine local parameters
	 localparam Idle = 2'b00,Raddr = 2'b10,Rdata = 2'b11 ,Waddr = 2'b10,Wdata = 2'b11;
	// Implement Write state machine
	// Outstanding write transactions are not supported by the slave i.e., master should assert bready to receive response on or before it starts sending the new transaction
	always @(posedge S_AXI_ACLK)                                 
	  begin                                 
	     if (S_AXI_ARESETN == 1'b0)                                 
	       begin                                 
	         axi_awready <= 0;                                 
	         axi_wready <= 0;                                 
	         axi_bvalid <= 0;                                 
	         axi_bresp <= 0;                                 
	         axi_awaddr <= 0;                                 
	         state_write <= Idle;                                 
	       end                                 
	     else                                  
	       begin                                 
	         case(state_write)                                 
	           Idle:                                      
	             begin                                 
	               if(S_AXI_ARESETN == 1'b1)                                  
	                 begin                                 
	                   axi_awready <= 1'b1;                                 
	                   axi_wready <= 1'b1;                                 
	                   state_write <= Waddr;                                 
	                 end                                 
	               else state_write <= state_write;                                 
	             end                                 
	           Waddr:        //At this state, slave is ready to receive address along with corresponding control signals and first data packet. Response valid is also handled at this state                                 
	             begin                                 
	               if (S_AXI_AWVALID && S_AXI_AWREADY)                                 
	                  begin                                 
	                    axi_awaddr <= S_AXI_AWADDR;                                 
	                    if(S_AXI_WVALID)                                  
	                      begin                                   
	                        axi_awready <= 1'b1;                                 
	                        state_write <= Waddr;                                 
	                        axi_bvalid <= 1'b1;                                 
	                      end                                 
	                    else                                  
	                      begin                                 
	                        axi_awready <= 1'b0;                                 
	                        state_write <= Wdata;                                 
	                        if (S_AXI_BREADY && axi_bvalid) axi_bvalid <= 1'b0;                                 
	                      end                                 
	                  end                                 
	               else                                  
	                  begin                                 
	                    state_write <= state_write;                                 
	                    if (S_AXI_BREADY && axi_bvalid) axi_bvalid <= 1'b0;                                 
	                   end                                 
	             end                                 
	          Wdata:        //At this state, slave is ready to receive the data packets until the number of transfers is equal to burst length                                 
	             begin                                 
	               if (S_AXI_WVALID)                                 
	                 begin                                 
	                   state_write <= Waddr;                                 
	                   axi_bvalid <= 1'b1;                                 
	                   axi_awready <= 1'b1;                                 
	                 end                                 
	                else                                  
	                 begin                                 
	                   state_write <= state_write;                                 
	                   if (S_AXI_BREADY && axi_bvalid) axi_bvalid <= 1'b0;                                 
	                 end                                              
	             end                                 
	          endcase                                 
	        end                                 
	      end                                 

	// Implement memory mapped register select and write logic generation
	// The write data is accepted and written to memory mapped registers when
	// axi_awready, S_AXI_WVALID, axi_wready and S_AXI_WVALID are asserted. Write strobes are used to
	// select byte enables of slave registers while writing.
	// These registers are cleared when reset (active low) is applied.
	// Slave register write enable is asserted when valid address and data are available
	// and the slave is ready to accept the write address and write data.
	 

	always @( posedge S_AXI_ACLK )
	begin
	  if ( S_AXI_ARESETN == 1'b0 )
	    begin
	      slv_reg0 <= 0;
	      slv_reg1 <= 0;
	      slv_reg2 <= 0;
	      slv_reg3 <= 0;
	      slv_reg4 <= 0;
	      slv_reg5 <= 0;
	      slv_reg6 <= 0;
	      slv_reg7 <= 0;
	    end 
	  else begin
        slv_reg0 <= 32'd0;
	    if (S_AXI_WVALID)
	      begin
	        case ( (S_AXI_AWVALID) ? S_AXI_AWADDR[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] : axi_awaddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] )
	          3'h0:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 0
	                slv_reg0[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h1:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 1
	                slv_reg1[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h2:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 2
	                slv_reg2[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h3:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 3
	                slv_reg3[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h4:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 4
	                slv_reg4[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h5:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 5
	                slv_reg5[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h6:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 6
	                slv_reg6[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          3'h7:
	            for ( byte_index = 0; byte_index <= (C_S_AXI_DATA_WIDTH/8)-1; byte_index = byte_index+1 )
	              if ( S_AXI_WSTRB[byte_index] == 1 ) begin
	                // Respective byte enables are asserted as per write strobes 
	                // Slave register 7
	                slv_reg7[(byte_index*8) +: 8] <= S_AXI_WDATA[(byte_index*8) +: 8];
	              end  
	          default : begin
	                      slv_reg0 <= slv_reg0;
	                      slv_reg1 <= slv_reg1;
	                      slv_reg2 <= slv_reg2;
	                      slv_reg3 <= slv_reg3;
	                      slv_reg4 <= slv_reg4;
	                      slv_reg5 <= slv_reg5;
	                      slv_reg6 <= slv_reg6;
	                      slv_reg7 <= slv_reg7;
	                    end
	        endcase
	      end
	  end
	end    

	// Implement read state machine
	  always @(posedge S_AXI_ACLK)                                       
	    begin                                       
	      if (S_AXI_ARESETN == 1'b0)                                       
	        begin                                       
	         //asserting initial values to all 0's during reset                                       
	         axi_arready <= 1'b0;                                       
	         axi_rvalid <= 1'b0;                                       
	         axi_rresp <= 1'b0;                                       
	         state_read <= Idle;                                       
	        end                                       
	      else                                       
	        begin                                       
	          case(state_read)                                       
	            Idle:     //Initial state inidicating reset is done and ready to receive read/write transactions                                       
	              begin                                                
	                if (S_AXI_ARESETN == 1'b1)                                        
	                  begin                                       
	                    state_read <= Raddr;                                       
	                    axi_arready <= 1'b1;                                       
	                  end                                       
	                else state_read <= state_read;                                       
	              end                                       
	            Raddr:        //At this state, slave is ready to receive address along with corresponding control signals                                       
	              begin                                       
	                if (S_AXI_ARVALID && S_AXI_ARREADY)                                       
	                  begin                                       
	                    state_read <= Rdata;                                       
	                    axi_araddr <= S_AXI_ARADDR;                                       
	                    axi_rvalid <= 1'b1;                                       
	                    axi_arready <= 1'b0;                                       
	                  end                                       
	                else state_read <= state_read;                                       
	              end                                       
	            Rdata:        //At this state, slave is ready to send the data packets until the number of transfers is equal to burst length                                       
	              begin                                           
	                if (S_AXI_RVALID && S_AXI_RREADY)                                       
	                  begin                                       
	                    axi_rvalid <= 1'b0;                                       
	                    axi_arready <= 1'b1;                                       
	                    state_read <= Raddr;                                       
	                  end                                       
	                else state_read <= state_read;                                       
	              end                                       
	           endcase                                       
	          end                                       
	        end                                         
	// Implement memory mapped register select and read logic generation
	  assign S_AXI_RDATA = (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h0) ? slv_reg0 : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h1) ? slv_reg1 : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h2) ? slv_reg2 : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h3) ? {30'd0, done, busy} : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h4) ? slv_reg4 : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h5) ? y_rdata  : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h6) ? slv_reg6 : (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'h7) ? slv_reg7 : 0; 
	// Add user logic here
    wire        wr_en  = S_AXI_WVALID && axi_wready;
    wire [2:0]  wr_sel = S_AXI_AWVALID ? S_AXI_AWADDR[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] : axi_awaddr [ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB];
    wire        x_we   = wr_en && (wr_sel == 3'd4);          // écriture dans XDATA
    wire        rd_y   = S_AXI_RVALID && S_AXI_RREADY &&
                         (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'd5);   // fin d'une lecture de YDATA
    
    wire        start  = slv_reg0[0];
    wire        clr    = slv_reg0[1];
    wire [15:0] n_in   = slv_reg1[15:0];
    wire [15:0] n_out  = slv_reg2[15:0];
    
    reg [10:0] xptr;
    reg [9:0]  yptr;
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN || clr) begin
            xptr <= 0;  yptr <= 0;
        end else begin
            if (x_we)  xptr <= xptr + 1;
            if (start) yptr <= 0;
            else if (rd_y) yptr <= yptr + 1;
        end
    end
    
    localparam integer MAX_IN  = 1024;
	localparam integer MAX_OUT = 512;
	localparam integer XW = 10;        // log2(MAX_IN)
	localparam integer YW = 9;         // log2(MAX_OUT)

	// ---------- 1. Signaux deduits du bus AXI-Lite ----------
	// (remplace les blocs "Ecriture/Lecture AXI-Lite" de dense_stream.v :
	//  ici, le gabarit Vivado fait deja ce travail)
	wire        wr_en  = S_AXI_WVALID && axi_wready;
	wire [2:0]  wr_sel = S_AXI_AWVALID ? S_AXI_AWADDR[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB]
	                                   : axi_awaddr [ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB];
	wire        x_we   = wr_en && (wr_sel == 3'd4);                 // ecriture dans XDATA
	wire        rd_y   = S_AXI_RVALID && S_AXI_RREADY &&
	                     (axi_araddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 3'd5);  // fin d'une lecture de YDATA

	wire        start_pulse = slv_reg0[0];          // CTRL bit 0 : start (1 cycle)
	wire        clr         = slv_reg0[1];          // CTRL bit 1 : remise a zero des pointeurs
	wire [15:0] n_in        = slv_reg1[15:0];
	wire [15:0] n_out       = slv_reg2[15:0];

	// ---------- 2. Pointeurs auto-incrementes (x en ecriture, y en lecture) ----------
	// (equivalent de la partie "Registres de configuration" de dense_stream.v)
	reg [10:0] xptr;
	reg [9:0]  yptr;

	always @(posedge S_AXI_ACLK) begin
	    if (S_AXI_ARESETN == 1'b0 || clr) begin
	        xptr <= 11'd0;
	        yptr <= 10'd0;
	    end else begin
	        if (x_we)            xptr <= xptr + 11'd1;
	        if (start_pulse)     yptr <= 10'd0;
	        else if (rd_y)       yptr <= yptr + 10'd1;
	    end
	end

	// ---------- 3. Memoires locales (dense_stream.v : "Memoires locales") ----------
	(* ram_style = "block" *) reg [31:0] x_mem [0:MAX_IN-1];
	(* ram_style = "block" *) reg [31:0] y_mem [0:MAX_OUT-1];
	reg  [31:0] x_rdata;

	wire [XW-1:0] x_raddr;
	wire          y_we;
	wire [YW-1:0] y_waddr;
	wire [31:0]   y_wdata;
	wire [YW-1:0] y_raddr;

	always @(posedge S_AXI_ACLK) begin
	    if (x_we) x_mem[xptr[XW-1:0]] <= S_AXI_WDATA;
	    x_rdata <= x_mem[x_raddr];
	end

	always @(posedge S_AXI_ACLK) begin
	    if (y_we) y_mem[y_waddr] <= y_wdata;
	    y_rdata <= y_mem[y_raddr];
	end

	// ---------- 4. Automate de controle (dense_stream.v : "Automate de controle") ----------
	localparam [2:0] ST_IDLE   = 3'd0,
	                 ST_CLEAR  = 3'd1,
	                 ST_XFETCH = 3'd2,
	                 ST_XWAIT  = 3'd3,
	                 ST_ROW    = 3'd4,
	                 ST_DRAIN  = 3'd5,
	                 ST_DONE   = 3'd6;

	reg [2:0]  state;
	reg [15:0] k;          // ligne courante (entree)
	reg [15:0] j;          // colonne courante (sortie)
	reg [31:0] xk;         // x[k]
	reg [15:0] wr_cnt;     // resultats ecrits dans y pour la ligne courante

	assign S_AXIS_TREADY = (state == ST_ROW);
	wire beat = S_AXIS_TVALID && S_AXIS_TREADY;

	assign x_raddr = k[XW-1:0];

	wire        clr_we = (state == ST_CLEAR);
	wire        add_valid;
	wire [31:0] add_data;
	wire [9:0]  add_user;

	assign y_we    = clr_we | add_valid;
	assign y_waddr = clr_we ? j[YW-1:0] : add_user[YW-1:0];
	assign y_wdata = clr_we ? 32'd0 : add_data;

	always @(posedge S_AXI_ACLK) begin
	    if (S_AXI_ARESETN == 1'b0) begin
	        state  <= ST_IDLE;
	        busy   <= 1'b0;
	        done   <= 1'b0;
	        k      <= 16'd0;
	        j      <= 16'd0;
	        xk     <= 32'd0;
	        wr_cnt <= 16'd0;
	    end else begin
	        if (add_valid) wr_cnt <= wr_cnt + 16'd1;

	        case (state)
	            ST_IDLE: begin
	                if (start_pulse) begin
	                    busy   <= 1'b1;
	                    done   <= 1'b0;
	                    k      <= 16'd0;
	                    j      <= 16'd0;
	                    wr_cnt <= 16'd0;
	                    if (n_in == 16'd0 || n_out == 16'd0) state <= ST_DONE;
	                    else                                 state <= ST_CLEAR;
	                end
	            end

	            ST_CLEAR: begin                       // y[0..n_out-1] <- 0
	                if (j == n_out - 16'd1) begin
	                    j     <= 16'd0;
	                    state <= ST_XFETCH;
	                end else begin
	                    j <= j + 16'd1;
	                end
	            end

	            ST_XFETCH: state <= ST_XWAIT;         // adresse k presentee a x_mem

	            ST_XWAIT: begin                       // x_rdata = x[k]
	                xk    <= x_rdata;
	                state <= ST_ROW;
	            end

	            ST_ROW: begin                         // un poids recu = une multiplication
	                if (beat) begin
	                    if (j == n_out - 16'd1) begin
	                        j     <= 16'd0;
	                        state <= ST_DRAIN;
	                    end else begin
	                        j <= j + 16'd1;
	                    end
	                end
	            end

	            ST_DRAIN: begin                       // attendre les n_out ecritures de la ligne
	                if (wr_cnt == n_out) begin
	                    wr_cnt <= 16'd0;
	                    k      <= k + 16'd1;
	                    if (k + 16'd1 == n_in) state <= ST_DONE;
	                    else                   state <= ST_XFETCH;
	                end
	            end

	            ST_DONE: begin
	                busy  <= 1'b0;
	                done  <= 1'b1;
	                state <= ST_IDLE;
	            end

	            default: state <= ST_IDLE;
	        endcase
	    end
	end

	// ---------- 5. Pipeline de calcul (dense_stream.v : "Pipeline de calcul") ----------
	wire        mul_valid;
	wire [31:0] mul_data;
	wire [9:0]  mul_user;

	floating_point_mult u_mul (
	    .aclk                 (S_AXI_ACLK),
	    .s_axis_a_tvalid      (beat),
	    .s_axis_a_tdata       (xk),
	    .s_axis_a_tuser       (j[9:0]),
	    .s_axis_b_tvalid      (beat),
	    .s_axis_b_tdata       (S_AXIS_TDATA),
	    .m_axis_result_tvalid (mul_valid),
	    .m_axis_result_tdata  (mul_data),
	    .m_axis_result_tuser  (mul_user)
	);

	// Quand le produit de j sort : lecture de y[j] ; au cycle suivant, y_rdata et
	// le produit (retarde d'un cycle) arrivent ensemble a l'additionneur.
	assign y_raddr = busy ? mul_user[YW-1:0] : yptr[YW-1:0];

	reg         p_valid;
	reg  [31:0] p_data;
	reg  [9:0]  p_user;

	always @(posedge S_AXI_ACLK) begin
	    p_valid <= mul_valid;
	    p_data  <= mul_data;
	    p_user  <= mul_user;
	end

	floating_point_add u_add (
	    .aclk                 (S_AXI_ACLK),
	    .s_axis_a_tvalid      (p_valid),
	    .s_axis_a_tdata       (y_rdata),
	    .s_axis_a_tuser       (p_user),
	    .s_axis_b_tvalid      (p_valid),
	    .s_axis_b_tdata       (p_data),
	    .m_axis_result_tvalid (add_valid),
	    .m_axis_result_tdata  (add_data),
	    .m_axis_result_tuser  (add_user)
	);
	// User logic ends

	endmodule
