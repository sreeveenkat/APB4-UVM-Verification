// Keeps its own copy of the register file (reference model) and checks
// read data, error response and wait state count of every transfer.
class apb_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(apb_scoreboard)

  uvm_analysis_imp #(apb_seq_item, apb_scoreboard) imp;
  virtual apb_if vif;

  localparam bit [31:0] ID_VALUE = 32'hA9B4_0001;

  bit [31:0]   model [16];
  int unsigned n_write, n_read, n_error, n_fail;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    imp = new("imp", this);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface not set for scoreboard")
    reset_model();
  endfunction

  function void reset_model();
    foreach (model[i]) model[i] = '0;
    model[0] = ID_VALUE;
  endfunction

  task run_phase(uvm_phase phase);
    forever begin
      @(negedge vif.presetn);
      reset_model();
    end
  endtask

  function void write(apb_seq_item tr);
    int          idx      = tr.addr[7:2];
    bit          addr_err = (tr.addr[1:0] != 0) || (idx >= 16);
    bit          exp_err  = addr_err || (tr.write && idx == 0);
    int unsigned exp_wait = model[1][1:0];
    bit [31:0]   exp_data = addr_err ? 32'h0 : model[idx[3:0]];

    if (tr.slverr !== exp_err)
      fail($sformatf("PSLVERR exp=%0b | %s", exp_err, tr.convert2string()));

    if (tr.waits != exp_wait)
      fail($sformatf("WAIT STATES exp=%0d | %s", exp_wait, tr.convert2string()));

    if (tr.write) begin
      n_write++;
      if (!exp_err)
        for (int b = 0; b < 4; b++)
          if (tr.strb[b]) model[idx][8*b +: 8] = tr.wdata[8*b +: 8];
    end
    else begin
      n_read++;
      if (tr.rdata !== exp_data)
        fail($sformatf("RDATA exp=0x%08h | %s", exp_data, tr.convert2string()));
    end

    if (exp_err) n_error++;
  endfunction

  function void fail(string msg);
    n_fail++;
    `uvm_error("SCB", msg)
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SCB", $sformatf("writes=%0d reads=%0d error_responses=%0d mismatches=%0d",
                               n_write, n_read, n_error, n_fail), UVM_LOW)
    if (n_write + n_read == 0)
      `uvm_error("SCB", "no transactions were checked")
  endfunction

endclass
