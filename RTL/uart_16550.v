// APB based UART, register compatible with the NS16550A (FIFO mode only, no modem lines).
module uart_16550 (
  input         PCLK,
  input         PRESETn,
  input  [31:0] PADDR,
  input  [31:0] PWDATA,
  input         PWRITE,
  input         PENABLE,
  input         PSEL,
  input         RXD,
  output [31:0] PRDATA,
  output        PREADY,
  output        PSLVERR,
  output        IRQ,
  output        TXD,
  output        baud_o
);

  wire [7:0] LCR;
  wire       tx_fifo_we, tx_fifo_clr, rx_fifo_re, rx_fifo_clr;
  wire       loopback, enable;

  wire [4:0] tx_fifo_count;
  wire       tx_fifo_empty, tx_fifo_full, tx_busy;

  wire [7:0] rx_data_out;
  wire [4:0] rx_fifo_count;
  wire       rx_idle, rx_fifo_empty, rx_fifo_full, push_rx_fifo;
  wire       rx_overrun, parity_error, framing_error, break_error, time_out;

  // loopback: the transmitter output feeds the receiver, TXD stays idle (high)
  wire TXDout;
  wire RXDin = loopback ? TXDout : RXD;
  assign TXD = loopback ? 1'b1 : TXDout;

  uart_reg u_reg (
    .PCLK          (PCLK),
    .PRESETn       (PRESETn),
    .PSEL          (PSEL),
    .PWRITE        (PWRITE),
    .PENABLE       (PENABLE),
    .PADDR         (PADDR),
    .PWDATA        (PWDATA),
    .tx_fifo_count (tx_fifo_count),
    .tx_fifo_empty (tx_fifo_empty),
    .tx_fifo_full  (tx_fifo_full),
    .tx_busy       (tx_busy),
    .rx_data_out   (rx_data_out),
    .rx_idle       (rx_idle),
    .rx_overrun    (rx_overrun),
    .parity_error  (parity_error),
    .framing_error (framing_error),
    .break_error   (break_error),
    .time_out      (time_out),
    .rx_fifo_count (rx_fifo_count),
    .rx_fifo_empty (rx_fifo_empty),
    .rx_fifo_full  (rx_fifo_full),
    .push_rx_fifo  (push_rx_fifo),
    .PRDATA        (PRDATA),
    .PREADY        (PREADY),
    .PSLVERR       (PSLVERR),
    .LCR           (LCR),
    .tx_fifo_we    (tx_fifo_we),
    .tx_fifo_clr   (tx_fifo_clr),
    .rx_fifo_re    (rx_fifo_re),
    .rx_fifo_clr   (rx_fifo_clr),
    .loopback      (loopback),
    .enable        (enable),
    .irq           (IRQ),
    .baud_o        (baud_o)
  );

  uart_tx u_tx (
    .pclk          (PCLK),
    .presetn       (PRESETn),
    .pwdata        (PWDATA[7:0]),
    .tx_fifo_push  (tx_fifo_we),
    .tx_fifo_clr   (tx_fifo_clr),
    .enable        (enable),
    .LCR           (LCR),
    .tx_fifo_count (tx_fifo_count),
    .busy          (tx_busy),
    .tx_fifo_empty (tx_fifo_empty),
    .tx_fifo_full  (tx_fifo_full),
    .TXD           (TXDout)
  );

  uart_rx u_rx (
    .PCLK          (PCLK),
    .PRESETn       (PRESETn),
    .RXD           (RXDin),
    .pop_rx_fifo   (rx_fifo_re),
    .rx_fifo_clr   (rx_fifo_clr),
    .enable        (enable),
    .LCR           (LCR),
    .rx_idle       (rx_idle),
    .rx_fifo_out   (rx_data_out),
    .rx_fifo_count (rx_fifo_count),
    .push_rx_fifo  (push_rx_fifo),
    .rx_fifo_empty (rx_fifo_empty),
    .rx_fifo_full  (rx_fifo_full),
    .rx_overrun    (rx_overrun),
    .parity_error  (parity_error),
    .framing_error (framing_error),
    .break_error   (break_error),
    .time_out      (time_out)
  );

endmodule
