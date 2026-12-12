// 16 x 8 FIFO used for the UART transmit and receive buffers.
// data_out always shows the entry at op_count (first word fall through),
// so a pop removes the word that is currently on data_out.
module uart_fifo (
  input            clk_in,
  input            rstn,        // synchronous, active low
  input      [7:0] data_in,
  input            push,
  input            pop,
  output     [7:0] data_out,
  output           fifo_empty,
  output           fifo_full,
  output reg [4:0] count
);

  reg [7:0] data_fifo [0:15];
  reg [3:0] ip_count;
  reg [3:0] op_count;

  // a push into a full FIFO is only accepted when a word leaves in the same cycle
  wire wr = push && (!fifo_full || pop);
  wire rd = pop && !fifo_empty;

  always @(posedge clk_in) begin
    if (!rstn) begin
      ip_count <= 4'd0;
      op_count <= 4'd0;
      count    <= 5'd0;
    end
    else begin
      if (wr)
        ip_count <= ip_count + 1'b1;
      if (rd)
        op_count <= op_count + 1'b1;
      case ({wr, rd})
        2'b10   : count <= count + 1'b1;
        2'b01   : count <= count - 1'b1;
        default : count <= count;
      endcase
    end
  end

  always @(posedge clk_in) begin
    if (wr)
      data_fifo[ip_count] <= data_in;
  end

  assign data_out   = data_fifo[op_count];
  assign fifo_empty = (count == 5'd0);
  assign fifo_full  = (count == 5'd16);

endmodule
