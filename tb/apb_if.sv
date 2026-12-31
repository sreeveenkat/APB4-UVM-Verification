interface apb_if (input logic pclk);

  logic        presetn;
  logic        psel;
  logic        penable;
  logic        pwrite;
  logic [7:0]  paddr;
  logic [31:0] pwdata;
  logic [3:0]  pstrb;
  logic [31:0] prdata;
  logic        pready;
  logic        pslverr;

  clocking drv_cb @(posedge pclk);
    default input #1step output #1;
    output psel, penable, pwrite, paddr, pwdata, pstrb;
    input  prdata, pready, pslverr;
  endclocking

  clocking mon_cb @(posedge pclk);
    default input #1step;
    input psel, penable, pwrite, paddr, pwdata, pstrb, prdata, pready, pslverr;
  endclocking

  // Reset is asserted asynchronously and released away from the clock edge
  task apply_reset(int cycles = 3);
    presetn = 1'b0;
    repeat (cycles) @(posedge pclk);
    @(negedge pclk);
    presetn = 1'b1;
  endtask

endinterface
