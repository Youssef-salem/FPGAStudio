// counter.v: a 4-bit up-counter. This is the hardware ("design under test").
//
// A `module` is a block of hardware. Its ports are the wires going in and out.
module counter (
    input  wire       clk,     // clock: the design updates on each rising edge
    input  wire       reset,   // synchronous reset: forces count back to 0
    input  wire       enable,  // count only while enable is 1
    output reg  [3:0] count    // 4 bits wide, so it counts 0..15 and then wraps to 0
);
    // `always @(posedge clk)` describes flip-flops: this runs once per rising clock edge.
    always @(posedge clk) begin
        if (reset)
            count <= 4'd0;            // 4'd0 means "4 bits wide, decimal value 0"
        else if (enable)
            count <= count + 4'd1;    // `<=` is a non-blocking assignment, used for flip-flops
    end
endmodule
