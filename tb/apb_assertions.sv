//-----------------------------------------------------------------------------
// APB protocol and DUT assertions (bound to apb_slave in tb_top)
//-----------------------------------------------------------------------------
module apb_assertions (
  input logic        pclk,
  input logic        presetn,
  input logic        psel,
  input logic        penable,
  input logic        pwrite,
  input logic [7:0]  paddr,
  input logic [31:0] pwdata,
  input logic [3:0]  pstrb,
  input logic [31:0] prdata,
  input logic        pready,
  input logic        pslverr
);
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `define APB_ASSERT(NAME, PROP) \
    NAME : assert property (@(posedge pclk) disable iff (!presetn) PROP) \
      else `uvm_error("SVA", `"NAME failed`")

  // ---------------- Master side protocol ----------------
  // SETUP phase is always followed by ACCESS phase
  `APB_ASSERT(a_setup_to_access, psel && !penable |=> psel && penable);
  // PENABLE is never high without PSEL
  `APB_ASSERT(a_penable_needs_psel, penable |-> psel);
  // A transfer cannot start directly in ACCESS: after IDLE comes SETUP
  `APB_ASSERT(a_idle_then_setup, !psel |=> !penable);
  // PENABLE drops after the transfer completes
  `APB_ASSERT(a_penable_drops, psel && penable && pready |=> !penable);
  // Address and control hold from SETUP into ACCESS
  `APB_ASSERT(a_stable_setup,
    psel && !penable |=> $stable({paddr, pwrite, pwdata, pstrb}));
  // Nothing changes while the slave inserts wait states
  `APB_ASSERT(a_stable_wait,
    psel && penable && !pready |=> $stable({psel, penable, paddr, pwrite, pwdata, pstrb}));
  // Strobes must be low during a read
  `APB_ASSERT(a_read_strb_low, psel && !pwrite |-> pstrb == 4'b0000);
  // No X/Z on the bus
  `APB_ASSERT(a_psel_known, !$isunknown(psel));
  `APB_ASSERT(a_ctrl_known, psel |-> !$isunknown({penable, pwrite, paddr, pstrb}));
  `APB_ASSERT(a_wdata_known, psel && pwrite |-> !$isunknown(pwdata));

  // ---------------- Slave side (DUT) ----------------
  // Error response only in the last cycle of a transfer
  `APB_ASSERT(a_slverr_timing, pslverr |-> psel && penable && pready);
  // PREADY only in the ACCESS phase
  `APB_ASSERT(a_pready_in_access, pready |-> psel && penable);
  // At most 3 wait states
  `APB_ASSERT(a_bounded_wait, $rose(penable) |-> ##[0:3] pready);
  // Read data is known when a read completes
  `APB_ASSERT(a_rdata_known, psel && penable && pready && !pwrite |-> !$isunknown(prdata));

  // ---------------- Cover properties ----------------
  c_zero_wait    : cover property (@(posedge pclk) $rose(penable) && pready);
  c_three_waits  : cover property (@(posedge pclk) $rose(penable) && !pready ##1 !pready ##1 !pready ##1 pready);
  c_back_to_back : cover property (@(posedge pclk) psel && penable && pready ##1 psel && !penable);
  c_slave_error  : cover property (@(posedge pclk) pslverr);
  c_reset_in_access : cover property (@(posedge pclk) psel && penable && !pready ##1 !presetn);

  `undef APB_ASSERT
endmodule
