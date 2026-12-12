// UART receiver: receive FSM, RX FIFO, break detection and receive time-out.
// enable is the 16x baud tick. The start bit is checked in its middle
// (8 ticks after the falling edge) and every following bit is sampled
// 16 ticks later, i.e. in the middle of the bit.
module uart_rx (
  input        PCLK,
  input        PRESETn,
  input        RXD,
  input        pop_rx_fifo,
  input        rx_fifo_clr,     // FCR[1], flushes the RX FIFO only
  input        enable,
  input  [7:0] LCR,
  output       rx_idle,
  output [7:0] rx_fifo_out,
  output [4:0] rx_fifo_count,
  output reg   push_rx_fifo,
  output       rx_fifo_empty,
  output       rx_fifo_full,
  output reg   rx_overrun,      // one cycle pulses, latched in the LSR
  output reg   parity_error,
  output reg   framing_error,
  output reg   break_error,
  output       time_out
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
             STOP1  = 4'b1011;

  reg [3:0] rx_state;
  reg [3:0] bit_counter;
  reg [7:0] rx_buffer;
  reg       rx_parity;
  reg       rxd_s1, rxd_s2;
  reg       rx_armed;           // line has been high since the last character
  reg [7:0] counter_b;          // break counter
  reg [9:0] counter_t;          // time-out counter

  wire rxd = rxd_s2;

  wire [3:0] last_bit = BIT4 + {2'b00, LCR[1:0]};

  wire [7:0] data_mask = (LCR[1:0] == 2'b00) ? 8'h1f :
                         (LCR[1:0] == 2'b01) ? 8'h3f :
                         (LCR[1:0] == 2'b10) ? 8'h7f : 8'hff;

  wire data_xor   = ^(rx_buffer & data_mask);
  wire exp_parity = LCR[5] ? ~LCR[4] : (LCR[4] ? data_xor : ~data_xor);

  // one character period in 16x ticks: start + data + parity + stop(s)
  wire [3:0] char_bits  = 4'd7 + {2'b00, LCR[1:0]} + {3'b000, LCR[3]};
  wire [7:0] stop_extra = !LCR[2]            ? 8'd0 :
                          (LCR[1:0] == 2'b00) ? 8'd8 : 8'd16;
  wire [7:0] char_ticks = {char_bits, 4'b0000} + stop_extra;

  // time-out after 4 character periods, break after 1 character period
  wire [9:0] toc_value = {char_ticks, 2'b00} - 10'd1;
  wire [7:0] brc_value = toc_value[9:2];

  // RXD comes from outside, synchronise it to PCLK
  always @(posedge PCLK) begin
    if (!PRESETn) begin
      rxd_s1 <= 1'b1;
      rxd_s2 <= 1'b1;
    end
    else begin
      rxd_s1 <= RXD;
      rxd_s2 <= rxd_s1;
    end
  end

  always @(posedge PCLK) begin
    if (!PRESETn) begin
      rx_state      <= IDLE;
      bit_counter   <= 4'd0;
      rx_buffer     <= 8'd0;
      rx_parity     <= 1'b0;
      rx_armed      <= 1'b0;
      push_rx_fifo  <= 1'b0;
      rx_overrun    <= 1'b0;
      parity_error  <= 1'b0;
      framing_error <= 1'b0;
    end
    else begin
      push_rx_fifo  <= 1'b0;
      rx_overrun    <= 1'b0;
      parity_error  <= 1'b0;
      framing_error <= 1'b0;

      case (rx_state)
        IDLE : begin
          bit_counter <= 4'd0;
          if (rxd)
            rx_armed <= 1'b1;
          else if (rx_armed) begin
            rx_armed <= 1'b0;
            rx_state <= START;
          end
        end

        START : if (enable) begin
          if (bit_counter == 4'd7) begin
            bit_counter <= 4'd0;
            if (!rxd) begin
              rx_buffer <= 8'd0;
              rx_state  <= BIT0;
            end
            else
              rx_state <= IDLE;       // glitch, not a start bit
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        PARITY : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter <= 4'd0;
            rx_parity   <= rxd;
            rx_state    <= STOP1;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        // only the first stop bit is checked
        STOP1 : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter   <= 4'd0;
            rx_state      <= IDLE;
            framing_error <= ~rxd;
            parity_error  <= LCR[3] && (rx_parity != exp_parity);
            if (rx_fifo_full && !pop_rx_fifo)
              rx_overrun   <= 1'b1;
            else
              push_rx_fifo <= 1'b1;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        BIT0, BIT1, BIT2, BIT3, BIT4, BIT5, BIT6, BIT7 : if (enable) begin
          if (bit_counter == 4'hf) begin
            bit_counter                  <= 4'd0;
            rx_buffer[rx_state - BIT0]   <= rxd;
            if (rx_state == last_bit)
              rx_state <= LCR[3] ? PARITY : STOP1;
            else
              rx_state <= rx_state + 1'b1;
          end
          else
            bit_counter <= bit_counter + 1'b1;
        end

        default : rx_state <= IDLE;
      endcase
    end
  end

  // break: RXD held low for a whole character period
  always @(posedge PCLK) begin
    if (!PRESETn) begin
      counter_b   <= 8'd159;
      break_error <= 1'b0;
    end
    else begin
      break_error <= !rxd && enable && (counter_b == 8'd1);
      if (rxd)
        counter_b <= brc_value;
      else if (enable && (counter_b != 8'd0))
        counter_b <= counter_b - 1'b1;
    end
  end

  // time-out: data in the FIFO but nothing received or read for 4 characters
  always @(posedge PCLK) begin
    if (!PRESETn)
      counter_t <= 10'd639;
    else if (push_rx_fifo || pop_rx_fifo || (rx_fifo_count == 5'd0))
      counter_t <= toc_value;
    else if (enable && (counter_t != 10'd0))
      counter_t <= counter_t - 1'b1;
  end

  assign time_out = (counter_t == 10'd0) && !rx_fifo_empty;
  assign rx_idle  = (rx_state == IDLE);

  uart_fifo rx_fifo (
    .clk_in     (PCLK),
    .rstn       (PRESETn & ~rx_fifo_clr),
    .data_in    (rx_buffer),
    .push       (push_rx_fifo),
    .pop        (pop_rx_fifo),
    .data_out   (rx_fifo_out),
    .fifo_empty (rx_fifo_empty),
    .fifo_full  (rx_fifo_full),
    .count      (rx_fifo_count)
  );

endmodule
