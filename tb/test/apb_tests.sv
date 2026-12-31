class apb_base_test extends uvm_test;
  `uvm_component_utils(apb_base_test)

  apb_env        env;
  virtual apb_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = apb_env::type_id::create("env", this);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface not set for test")
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    uvm_top.print_topology();
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wait (vif.presetn === 1'b1);
    run_stimulus();
    repeat (5) @(posedge vif.pclk);
    phase.drop_objection(this);
  endtask

  // overridden by each test
  virtual task run_stimulus();
  endtask

  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    if (rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL) == 0)
      `uvm_info("RESULT", $sformatf("** TEST PASSED : %s **", get_type_name()), UVM_NONE)
    else
      `uvm_info("RESULT", $sformatf("** TEST FAILED : %s **", get_type_name()), UVM_NONE)
  endfunction
endclass

`define APB_SIMPLE_TEST(TEST, SEQ) \
class TEST extends apb_base_test; \
  `uvm_component_utils(TEST) \
  function new(string name, uvm_component parent); super.new(name, parent); endfunction \
  task run_stimulus(); \
    SEQ seq = SEQ::type_id::create("seq"); \
    seq.start(env.agent.sqr); \
  endtask \
endclass

`APB_SIMPLE_TEST(apb_reg_test,    apb_reg_seq)
`APB_SIMPLE_TEST(apb_strobe_test, apb_strobe_seq)
`APB_SIMPLE_TEST(apb_error_test,  apb_error_seq)
`APB_SIMPLE_TEST(apb_wait_test,   apb_wait_seq)
`APB_SIMPLE_TEST(apb_random_test, apb_random_seq)

`undef APB_SIMPLE_TEST

// Reset asserted in the middle of transfers
class apb_reset_test extends apb_base_test;
  `uvm_component_utils(apb_reset_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task run_stimulus();
    apb_base_seq   helper = apb_base_seq::type_id::create("helper");
    apb_random_seq traffic;

    repeat (5) begin
      // fill registers and select 3 wait states so ACCESS phase is long
      for (int i = 2; i < 16; i++) begin
        helper.start(env.agent.sqr);              // no body, sets the sequencer
        helper.write_reg(i * 4, $urandom());
      end
      helper.write_reg(8'h04, 3);

      traffic = apb_random_seq::type_id::create("traffic");
      traffic.count = 20;
      fork
        traffic.start(env.agent.sqr);
        begin
          repeat ($urandom_range(5, 30)) @(posedge vif.pclk);
          wait (vif.psel === 1'b1 && vif.penable === 1'b1);
          #2 vif.apply_reset();                   // hit during ACCESS
        end
      join

      helper.read_all();                          // registers must be cleared
    end

    if (env.agent.drv.n_aborted != 5)
      `uvm_error("RST", $sformatf("expected 5 aborted transfers, got %0d", env.agent.drv.n_aborted))
    else
      `uvm_info("RST", "reset hit all 5 transfers in ACCESS phase", UVM_LOW)
  endtask
endclass
