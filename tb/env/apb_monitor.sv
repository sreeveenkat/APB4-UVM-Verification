class apb_monitor extends uvm_monitor;
  `uvm_component_utils(apb_monitor)

  virtual apb_if vif;
  uvm_analysis_port #(apb_seq_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface not set for monitor")
  endfunction

  task run_phase(uvm_phase phase);
    int unsigned waits, idle;
    forever begin
      @(vif.mon_cb);
      if (vif.presetn !== 1'b1) begin
        waits = 0;
        idle  = 0;
      end
      else if (vif.mon_cb.psel !== 1'b1) begin
        idle++;
      end
      else if (vif.mon_cb.penable !== 1'b1) begin
        waits = 0;                              // SETUP phase
      end
      else if (vif.mon_cb.pready !== 1'b1) begin
        waits++;                                // wait state
      end
      else begin                                // transfer complete
        apb_seq_item tr = apb_seq_item::type_id::create("tr");
        tr.write  = vif.mon_cb.pwrite;
        tr.addr   = vif.mon_cb.paddr;
        tr.wdata  = vif.mon_cb.pwdata;
        tr.strb   = vif.mon_cb.pstrb;
        tr.rdata  = vif.mon_cb.prdata;
        tr.slverr = vif.mon_cb.pslverr;
        tr.waits  = waits;
        tr.idle   = idle;
        idle = 0;
        `uvm_info("MON", tr.convert2string(), UVM_HIGH)
        ap.write(tr);
      end
    end
  endtask

endclass
