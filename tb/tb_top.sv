`timescale 1ns/1ps
module tb_top;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import apb_pkg::*;

  logic pclk = 0;
  always #5 pclk = ~pclk;   // 100 MHz

  apb_if vif (pclk);

  apb_slave dut (
    .pclk    (pclk),
    .presetn (vif.presetn),
    .psel    (vif.psel),
    .penable (vif.penable),
    .pwrite  (vif.pwrite),
    .paddr   (vif.paddr),
    .pwdata  (vif.pwdata),
    .pstrb   (vif.pstrb),
    .prdata  (vif.prdata),
    .pready  (vif.pready),
    .pslverr (vif.pslverr)
  );

  bind apb_slave apb_assertions u_sva (.*);

  initial vif.apply_reset();

  initial begin
    uvm_config_db#(virtual apb_if)::set(null, "*", "vif", vif);
    run_test();
  end

  // Watchdog
  initial begin
    #1ms;
    `uvm_fatal("TIMEOUT", "simulation did not finish")
  end
endmodule
