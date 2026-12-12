// UART transmitter: TX FIFO plus the transmit FSM.
// enable is the 16x baud tick from the baud generator, so every bit of the
// character frame lasts 16 enable pulses.
module uart_tx (
  input        pclk,
  input        presetn,
  input  [7:0] pwdata,
  input        tx_fifo_push,
  input        tx_fifo_clr,     // FCR[2], flushes the TX FIFO only
  input        enable,
  input  [7:0] LCR,
  output [4:0] tx_fifo_count,
  output       busy,
  output       tx_fifo_empty,
  output       tx_fifo_full,
  output reg   TXD
);

  localparam IDLE   = 4'b0000,
             START  = 4'b0001,
             BIT0   = 4'b0010,
             BIT1   = 4'b0011,
             BIT2   = 4'b0100,
             BIT3   = 4'b0101,
             BIT4   = 4'b0110,
             BIT5   = 4'b0111,
             BIT6   = 4'b1000,
             BIT7   = 4'b1001,
             PARITY = 4'b1010,
             STOP1  = 4'b1011,
             STOP2  = 4'b1100;

  reg  [3:0] tx_state;
  reg  [3:0] bit_counter;
  reg  [7:0] tx_buffer;
  reg        TXD_tmp;
  wire [7:0] tx_fifo_out;

  // last data bit state for 5, 6, 7 or 8 bit characters
  wire [3:0] last_bit = BIT4 + {2'b00, LCR[1:0]};

  wire [7:0] data_mask = (LCR[1:0] == 2'b00) ? 8'h1f :
                         (LCR[1:0] == 2'b01) ? 8'h3f :
                         (LCR[1:0] == 2'b10) ? 8'h7f : 8'hff;

  // LCR[4] = 1 even parity, 0 odd parity, LCR[5] = 1 stick parity (inverse of LCR[4])
  wire data_xor   = ^(tx_buffer & data_mask);
  wire parity_bit = LCR[5] ? ~LCR[4] : (LCR[4] ? data_xor : ~data_xor);

  // 1.5 stop bits for 5 bit characters, 2 otherwise
  wire [3:0] stop2_len = (LCR[1:0] == 2'b00) ? 4'd7 : 4'hf;

  wire pop_tx_fifo = (tx_state == IDLE) && enable && !tx_fifo_empty;

  uart_fifo tx_fifo (
    .clk_in     (pclk),
    .rstn       (presetn & ~tx_fifo_clr),
    .data_in    (pwdata),
    .push       (tx_fifo_push),
    .pop        (pop_tx_fifo),
    .data_out   (tx_fifo_out),
    .fifo_empty (tx_fifo_empty),
    .fifo_full  (tx_fifo_full),
    .count      (tx_fifo_count)
  );

  always @(posedge pclk) begin
    if (!presetn) begin
      tx_state    <= IDLE;
      bit_counter <= 4'd0;
      tx_buffer   <= 8'd0;
    end
    else begin
      case (tx_state)
        IDLE : begin
          bit_counter <= 4'd0;
          if (pop_tx_fifo) begin
            tx_buffer <= tx_fifo_out;
            tx_state  <= START;
          end
        end

        START : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter <= 4'd0;
            tx_state    <= BIT0;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        PARITY : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter <= 4'd0;
            tx_state    <= STOP1;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        STOP1 : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter <= 4'd0;
            tx_state    <= LCR[2] ? STOP2 : IDLE;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        STOP2 : if (enable) begin
          if (bit_counter == stop2_len) begin
            bit_counter <= 4'd0;
            tx_state    <= IDLE;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        BIT0, BIT1, BIT2, BIT3, BIT4, BIT5, BIT6, BIT7 : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter <= 4'd0;
            if (tx_state == last_bit)
              tx_state <= LCR[3] ? PARITY : STOP1;
            else
              tx_state <= tx_state + 1'b1;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        default : tx_state <= IDLE;
      endcase
    end
  end

  always @(*) begin
    case (tx_state)
      IDLE           : TXD_tmp = 1'b1;
      START          : TXD_tmp = 1'b0;
      PARITY         : TXD_tmp = parity_bit;
      STOP1, STOP2   : TXD_tmp = 1'b1;
      BIT0, BIT1, BIT2, BIT3,
      BIT4, BIT5, BIT6, BIT7 : TXD_tmp = tx_buffer[tx_state - BIT0];
      default        : TXD_tmp = 1'b1;
    endcase
  end

  // LCR[6] break control forces the line low
  always @(posedge pclk) begin
    if (!presetn)
      TXD <= 1'b1;
    else
      TXD <= LCR[6] ? 1'b0 : TXD_tmp;
  end

  assign busy = (tx_state != IDLE);

endmodule
