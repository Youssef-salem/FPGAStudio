`timescale 1ns / 1ps
// counter_tb.v: a testbench. It is NOT hardware; it only drives inputs and watches outputs.
module counter_tb;
    reg        clk    = 0;
    reg        reset  = 1;
    reg        enable = 0;
    wire [3:0] count;

    // Create one copy ("instance") of the counter, called dut (design under test).
    counter dut (.clk(clk), .reset(reset), .enable(enable), .count(count));

    always #5 clk = ~clk;  // flip the clock every 5 ns, so one full period is 10 ns (100 MHz)

    initial begin
        $dumpfile("waves.vcd");    // the waveform file FPGA Studio reads
        $dumpvars(0, counter_tb);  // record every signal in this testbench and below

        #12  reset  = 0;           // `#12` means "wait 12 ns"
        #10  enable = 1;
        #200 enable = 0;
        #20  $display("Final count = %0d", count);
        $finish;                   // stop; without this the simulation runs forever
    end
endmodule
