class apb_seq_item extends uvm_sequence_item;

  // stimulus
  rand bit        write;
  rand bit [7:0]  addr;
  rand bit [31:0] wdata;
  rand bit [3:0]  strb;
  rand int unsigned idle;     // idle cycles before the SETUP phase

  // response, filled by driver / monitor
  bit [31:0]   rdata;
  bit          slverr;
  int unsigned waits;         // wait states seen
  bit          aborted;       // transfer killed by reset

  constraint c_addr {
    addr dist { [8'h00:8'h3F] :/ 85, [8'h40:8'hFF] :/ 15 };
  }
  constraint c_align { addr[1:0] dist { 2'b00 := 90, [2'b01:2'b11] :/ 10 }; }
  constraint c_strb  { if (write == 1'b0) strb == 4'b0000; }
  constraint c_idle  { idle dist { 0 := 60, [1:3] :/ 40 }; }
  constraint c_wdata {
    wdata dist { 32'h0000_0000 := 5, 32'hFFFF_FFFF := 5, [32'h1:32'hFFFF_FFFE] :/ 90 };
  }

  `uvm_object_utils_begin(apb_seq_item)
    `uvm_field_int(write,  UVM_DEFAULT)
    `uvm_field_int(addr,   UVM_DEFAULT | UVM_HEX)
    `uvm_field_int(wdata,  UVM_DEFAULT | UVM_HEX)
    `uvm_field_int(strb,   UVM_DEFAULT | UVM_BIN)
    `uvm_field_int(idle,   UVM_DEFAULT | UVM_DEC)
    `uvm_field_int(rdata,  UVM_DEFAULT | UVM_HEX)
    `uvm_field_int(slverr, UVM_DEFAULT)
    `uvm_field_int(waits,  UVM_DEFAULT | UVM_DEC)
  `uvm_object_utils_end

  function new(string name = "apb_seq_item");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf("%s addr=0x%02h wdata=0x%08h strb=%04b rdata=0x%08h slverr=%0b waits=%0d",
                     write ? "WRITE" : "READ ", addr, wdata, strb, rdata, slverr, waits);
  endfunction

endclass
