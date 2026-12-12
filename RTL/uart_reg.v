// UART register file: APB slave, 16550 registers, interrupts and baud generator.
//
// Register map (32 bit slots, upper 24 bits read as 0), word index = PADDR[6:2]
//   0x00  RBR (R) receive FIFO      / THR (W) transmit FIFO
//   0x04  IER                       0x08  IIR (R) / FCR (W)
//   0x0C  LCR                       0x10  MCR (bit 4 = loopback)
//   0x14  LSR (R)                   0x18  MSR (R, no modem: reads 0)
//   0x1C  DIV1 (divisor LSB)        0x20  DIV2 (divisor MSB)
module uart_reg (
  input             PCLK,
  input             PRESETn,
  input             PSEL,
  input             PWRITE,
  input             PENABLE,
  input      [31:0] PADDR,
  input      [31:0] PWDATA,
  // transmitter
  input      [4:0]  tx_fifo_count,
  input             tx_fifo_empty,
  input             tx_fifo_full,
  input             tx_busy,
  // receiver
  input      [7:0]  rx_data_out,
  input             rx_idle,
  input             rx_overrun,
  input             parity_error,
  input             framing_error,
  input             break_error,
  input             time_out,
  input      [4:0]  rx_fifo_count,
  input             rx_fifo_empty,
  input             rx_fifo_full,
  input             push_rx_fifo,
  // APB
  output     [31:0] PRDATA,
  output            PREADY,
  output            PSLVERR,
  // control
  output reg [7:0]  LCR,
  output            tx_fifo_we,
  output            tx_fifo_clr,
  output            rx_fifo_re,
  output            rx_fifo_clr,
  output            loopback,
  output            enable,         // 16x baud tick to TX and RX
  output reg        irq,
  output            baud_o
);

  localparam IDLE   = 2'b00,
             SETUP  = 2'b01,
             ACCESS = 2'b10;

  localparam A_DATA = 5'h0,
             A_IER  = 5'h1,
             A_IIR  = 5'h2,     // FCR on write
             A_LCR  = 5'h3,
             A_MCR  = 5'h4,
             A_LSR  = 5'h5,
             A_MSR  = 5'h6,
             A_DIV1 = 5'h7,
             A_DIV2 = 5'h8;

  reg  [1:0]  state;
  reg  [3:0]  IER;
  reg  [7:0]  FCR;
  reg  [4:0]  MCR;
  reg  [3:0]  IIR;
  reg  [7:0]  DIV1, DIV2;
  reg  [15:0] dlc;
  reg         start_dlc;
  reg         lsr_oe, lsr_pe, lsr_fe, lsr_bi;
  reg         rx_int, tx_int, last_tx_fifo_empty;
  reg  [7:0]  rdata;

  wire [4:0]  addr = PADDR[6:2];
  wire [7:0]  LSR;
  wire [15:0] DIVISOR = {DIV2, DIV1};

  // ---------------------------------------------------------------- APB FSM
  // IDLE -> SETUP when selected, SETUP -> ACCESS in the PENABLE cycle,
  // ACCESS drives PREADY and completes the transfer (one wait state).
  always @(posedge PCLK) begin
    if (!PRESETn)
      state <= IDLE;
    else begin
      case (state)
        IDLE    : if (PSEL) state <= SETUP;
        SETUP   : state <= (PSEL && PENABLE) ? ACCESS : IDLE;
        ACCESS  : state <= IDLE;
        default : state <= IDLE;
      endcase
    end
  end

  wire access = (state == ACCESS) && PSEL && PENABLE;
  wire we     = access &&  PWRITE;
  wire re     = access && !PWRITE;

  assign PREADY  = (state == ACCESS);
  assign PSLVERR = 1'b0;

  // ---------------------------------------------------------- registers
  always @(posedge PCLK) begin
    if (!PRESETn) begin
      IER  <= 4'h0;
      FCR  <= 8'hc0;
      LCR  <= 8'h03;
      MCR  <= 5'h00;
      DIV1 <= 8'h00;
      DIV2 <= 8'h00;
    end
    else if (we) begin
      case (addr)
        A_IER  : IER  <= PWDATA[3:0];
        A_IIR  : FCR  <= PWDATA[7:0];
        A_LCR  : LCR  <= PWDATA[7:0];
        A_MCR  : MCR  <= PWDATA[4:0];
        A_DIV1 : DIV1 <= PWDATA[7:0];
        A_DIV2 : DIV2 <= PWDATA[7:0];
        default : ;
      endcase
    end
  end

  assign tx_fifo_we  = we && (addr == A_DATA);
  assign rx_fifo_re  = re && (addr == A_DATA);
  assign rx_fifo_clr = we && (addr == A_IIR) && PWDATA[1];
  assign tx_fifo_clr = we && (addr == A_IIR) && PWDATA[2];
  assign loopback    = MCR[4];

  wire lsr_rd = re && (addr == A_LSR);
  wire iir_rd = re && (addr == A_IIR);

  // ------------------------------------------------------- line status
  // error bits are set by the receiver and cleared by reading the LSR
  always @(posedge PCLK) begin
    if (!PRESETn) begin
      lsr_oe <= 1'b0;
      lsr_pe <= 1'b0;
      lsr_fe <= 1'b0;
      lsr_bi <= 1'b0;
    end
    else begin
      lsr_oe <= (lsr_oe && !lsr_rd) || rx_overrun;
      lsr_pe <= (lsr_pe && !lsr_rd) || parity_error;
      lsr_fe <= (lsr_fe && !lsr_rd) || framing_error;
      lsr_bi <= (lsr_bi && !lsr_rd) || break_error;
    end
  end

  assign LSR = { (lsr_pe | lsr_fe | lsr_bi),        // 7 FIFO error
                 (tx_fifo_empty & ~tx_busy),         // 6 transmitter empty
                 tx_fifo_empty,                      // 5 TX FIFO empty
                 lsr_bi,                             // 4 break
                 lsr_fe,                             // 3 framing error
                 lsr_pe,                             // 2 parity error
                 lsr_oe,                             // 1 overrun
                 ~rx_fifo_empty };                   // 0 data ready

  // -------------------------------------------------------- interrupts
  wire ls_int = lsr_oe | lsr_pe | lsr_fe | lsr_bi;

  reg rx_fifo_over_threshold;
  always @(*) begin
    case (FCR[7:6])
      2'b00   : rx_fifo_over_threshold = (rx_fifo_count >= 5'd1);
      2'b01   : rx_fifo_over_threshold = (rx_fifo_count >= 5'd4);
      2'b10   : rx_fifo_over_threshold = (rx_fifo_count >= 5'd8);
      default : rx_fifo_over_threshold = (rx_fifo_count >= 5'd14);
    endcase
  end

  always @(posedge PCLK) begin
    if (!PRESETn) begin
      rx_int             <= 1'b0;
      tx_int             <= 1'b0;
      last_tx_fifo_empty <= 1'b0;
    end
    else begin
      rx_int             <= rx_fifo_over_threshold;
      last_tx_fifo_empty <= tx_fifo_empty;
      // TX empty interrupt: set when the TX FIFO becomes empty,
      // cleared by reading it from the IIR or by writing the THR
      if ((iir_rd && (IIR == 4'h2)) || tx_fifo_we)
        tx_int <= 1'b0;
      else if (tx_fifo_empty && !last_tx_fifo_empty)
        tx_int <= 1'b1;
    end
  end

  // priority: line status, receive data, receive time-out, TX empty
  always @(posedge PCLK) begin
    if (!PRESETn) begin
      IIR <= 4'h1;
      irq <= 1'b0;
    end
    else begin
      if (IER[2] && ls_int)
        IIR <= 4'h6;
      else if (IER[0] && rx_int)
        IIR <= 4'h4;
      else if (IER[0] && time_out)
        IIR <= 4'hc;
      else if (IER[1] && tx_int)
        IIR <= 4'h2;
      else
        IIR <= 4'h1;

      irq <= (IER[2] && ls_int) || (IER[0] && (rx_int || time_out)) || (IER[1] && tx_int);
    end
  end

  // ---------------------------------------------------- baud generator
  // dlc counts DIVISOR PCLK cycles per 16x tick. Writing DIV1 (re)starts it.
  always @(posedge PCLK) begin
    if (!PRESETn) begin
      dlc       <= 16'd0;
      start_dlc <= 1'b0;
    end
    else if (we && (addr == A_DIV1)) begin
      dlc       <= 16'd0;
      start_dlc <= 1'b1;
    end
    else if (start_dlc) begin
      if (dlc == 16'd0)
        dlc <= DIVISOR - 1'b1;
      else
        dlc <= dlc - 1'b1;
    end
  end

  assign enable = start_dlc && (dlc == 16'd0) && (DIVISOR != 16'd0);
  assign baud_o = enable;

  // ---------------------------------------------------------- read data
  always @(*) begin
    case (addr)
      A_DATA  : rdata = rx_data_out;
      A_IER   : rdata = {4'h0, IER};
      A_IIR   : rdata = {4'hc, IIR};
      A_LCR   : rdata = LCR;
      A_MCR   : rdata = {3'b000, MCR};
      A_LSR   : rdata = LSR;
      A_MSR   : rdata = 8'h00;
      A_DIV1  : rdata = DIV1;
      A_DIV2  : rdata = DIV2;
      default : rdata = 8'h00;
    endcase
  end

  assign PRDATA = re ? {24'h0, rdata} : 32'h0;

endmodule
