class apb_coverage extends uvm_subscriber #(apb_seq_item);
  `uvm_component_utils(apb_coverage)

  typedef enum {OK, ID_WRITE, UNALIGNED, UNMAPPED} resp_e;

  apb_seq_item tr;
  resp_e       resp;
  bit          read_after_write;     // read of the address written just before
  bit          prev_write;
  bit [7:0]    prev_addr;

  covergroup apb_cg;
    option.per_instance = 1;

    cp_dir  : coverpoint tr.write { bins read = {0}; bins write = {1}; }

    // every register is accessed
    cp_reg  : coverpoint tr.addr[5:2] iff (tr.addr[7:6] == 0 && tr.addr[1:0] == 0) {
      bins reg_idx[] = {[0:15]};
    }

    cp_resp : coverpoint resp;

    // all 16 byte strobe combinations
    cp_strb : coverpoint tr.strb iff (tr.write) { bins strb[] = {[0:15]}; }

    cp_wdata : coverpoint tr.wdata iff (tr.write) {
      bins zeros  = {32'h0000_0000};
      bins ones   = {32'hFFFF_FFFF};
      bins alt_a  = {32'hAAAA_AAAA};
      bins alt_5  = {32'h5555_5555};
      bins others = default;
    }

    cp_wait : coverpoint tr.waits { bins w[] = {[0:3]}; }

    cp_idle : coverpoint tr.idle {
      bins back_to_back = {0};
      bins gap          = {[1:$]};
    }

    // order of transfers: W->W, W->R, R->W, R->R
    cp_order : coverpoint {prev_write, tr.write} { bins seq[] = {[0:3]}; }

    cp_raw : coverpoint read_after_write { bins hit = {1}; }

    x_dir_reg  : cross cp_dir, cp_reg;
    x_dir_wait : cross cp_dir, cp_wait;
    x_dir_idle : cross cp_dir, cp_idle;
    x_dir_resp : cross cp_dir, cp_resp {
      // a read of the ID register is legal
      ignore_bins id_read = binsof(cp_dir.read) && binsof(cp_resp) intersect {ID_WRITE};
    }
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_cg = new();
  endfunction

  function void write(apb_seq_item t);
    tr = t;
    if      (t.addr[1:0] != 0)         resp = UNALIGNED;
    else if (t.addr[7:2] >= 16)        resp = UNMAPPED;
    else if (t.write && t.addr == 0)   resp = ID_WRITE;
    else                               resp = OK;
    read_after_write = !t.write && prev_write && (t.addr == prev_addr);
    apb_cg.sample();
    prev_write = t.write;
    prev_addr  = t.addr;
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage of this test = %.2f %%",
                               apb_cg.get_inst_coverage()), UVM_LOW)
  endfunction

endclass
