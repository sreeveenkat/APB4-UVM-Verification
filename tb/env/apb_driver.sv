class apb_driver extends uvm_driver #(apb_seq_item);
  `uvm_component_utils(apb_driver)

  virtual apb_if vif;
  int unsigned n_aborted;     // transfers killed by reset
  local time last_edge;      // time of the last clock edge the driver waited for

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface not set for driver")
  endfunction

  task run_phase(uvm_phase phase);
    idle_bus();
    forever begin
      seq_item_port.get_next_item(req);
      wait (vif.presetn === 1'b1);

      // drive the transfer, but give up if reset arrives in the middle
      fork
        drive(req);
        begin
          @(negedge vif.presetn);
          req.aborted = 1;
        end
      join_any
      disable fork;

      if (req.aborted) begin
        n_aborted++;
        idle_bus();
        wait (vif.presetn === 1'b1);
      end
      seq_item_port.item_done();
    end
  endtask

  task tick();
    @(vif.drv_cb);
    last_edge = $time;
  endtask

  task idle_bus();
    vif.drv_cb.psel    <= 1'b0;
    vif.drv_cb.penable <= 1'b0;
    vif.drv_cb.pwrite  <= 1'b0;
    vif.drv_cb.paddr   <= '0;
    vif.drv_cb.pwdata  <= '0;
    vif.drv_cb.pstrb   <= '0;
  endtask

  task drive(apb_seq_item tr);
    if ($time !== last_edge) tick();      // align to the clock
    repeat (tr.idle) tick();

    // SETUP phase
    vif.drv_cb.psel    <= 1'b1;
    vif.drv_cb.penable <= 1'b0;
    vif.drv_cb.pwrite  <= tr.write;
    vif.drv_cb.paddr   <= tr.addr;
    vif.drv_cb.pwdata  <= tr.wdata;
    vif.drv_cb.pstrb   <= tr.strb;
    tick();

    // ACCESS phase, wait for PREADY
    vif.drv_cb.penable <= 1'b1;
    do tick(); while (vif.drv_cb.pready !== 1'b1);

    tr.rdata  = vif.drv_cb.prdata;
    tr.slverr = vif.drv_cb.pslverr;

    // back to idle; a following item with idle==0 overrides this (back to back)
    vif.drv_cb.psel    <= 1'b0;
    vif.drv_cb.penable <= 1'b0;
  endtask

endclass
