// Base sequence with read / write helper tasks
class apb_base_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(apb_base_seq)

  function new(string name = "apb_base_seq");
    super.new(name);
  endfunction

  task write_reg(bit [7:0] a, bit [31:0] d, bit [3:0] s = 4'hF, int unsigned gap = 1);
    apb_seq_item tr = apb_seq_item::type_id::create("tr");
    start_item(tr);
    tr.write = 1;  tr.addr = a;  tr.wdata = d;  tr.strb = s;  tr.idle = gap;
    finish_item(tr);
  endtask

  task read_reg(bit [7:0] a, int unsigned gap = 1);
    apb_seq_item tr = apb_seq_item::type_id::create("tr");
    start_item(tr);
    tr.write = 0;  tr.addr = a;  tr.wdata = 0;  tr.strb = 0;  tr.idle = gap;
    finish_item(tr);
  endtask

  task read_all();
    for (int i = 0; i < 16; i++) read_reg(i * 4);
  endtask
endclass

// Reset values, write/read of every register, corner data patterns
class apb_reg_seq extends apb_base_seq;
  `uvm_object_utils(apb_reg_seq)
  function new(string name = "apb_reg_seq"); super.new(name); endfunction

  task body();
    bit [31:0] pattern[4] = '{32'h0000_0000, 32'hFFFF_FFFF, 32'hAAAA_AAAA, 32'h5555_5555};

    read_all();                                   // reset values

    for (int i = 2; i < 16; i++) write_reg(i * 4, $urandom());
    read_all();                                   // no register aliasing

    foreach (pattern[p])
      for (int i = 2; i < 16; i++) begin
        write_reg(i * 4, pattern[p]);
        read_reg(i * 4);                          // read after write
      end
  endtask
endclass

// All 16 PSTRB combinations
class apb_strobe_seq extends apb_base_seq;
  `uvm_object_utils(apb_strobe_seq)
  function new(string name = "apb_strobe_seq"); super.new(name); endfunction

  task body();
    for (int s = 0; s < 16; s++) begin
      write_reg(8'h08, 32'h1122_3344);
      write_reg(8'h08, 32'hAABB_CCDD, s);
      read_reg(8'h08);
    end
  endtask
endclass

// Every error condition, then check that nothing was corrupted
class apb_error_seq extends apb_base_seq;
  `uvm_object_utils(apb_error_seq)
  function new(string name = "apb_error_seq"); super.new(name); endfunction

  task body();
    for (int i = 2; i < 16; i++) write_reg(i * 4, $urandom());

    write_reg(8'h00, 32'hDEAD_BEEF);              // write to read-only ID
    read_reg(8'h00);

    for (int off = 1; off < 4; off++) begin       // unaligned
      write_reg(8'h08 + off, $urandom());
      read_reg(8'h08 + off);
    end

    write_reg(8'h40, $urandom());                 // first unmapped address
    read_reg(8'h40);
    write_reg(8'h48, $urandom());                 // would alias 0x08 if decode was wrong
    write_reg(8'hFC, $urandom());                 // last address
    read_reg(8'hFC);

    read_all();
  endtask
endclass

// Every wait state setting, with gaps and back to back
class apb_wait_seq extends apb_base_seq;
  `uvm_object_utils(apb_wait_seq)
  function new(string name = "apb_wait_seq"); super.new(name); endfunction

  task body();
    for (int w = 0; w < 4; w++) begin
      write_reg(8'h04, w);
      for (int gap = 0; gap < 2; gap++) begin
        write_reg(8'h10, $urandom(), 4'hF, gap);  // W
        read_reg (8'h10, gap);                    // R after W
        read_reg (8'h04, gap);                    // R after R
        write_reg(8'h14, $urandom(), 4'hF, gap);  // W after R
        write_reg(8'h18, $urandom(), 4'hF, gap);  // W after W
      end
    end
  endtask
endclass

// Constrained random traffic
class apb_random_seq extends apb_base_seq;
  `uvm_object_utils(apb_random_seq)

  int unsigned count = 1000;

  function new(string name = "apb_random_seq"); super.new(name); endfunction

  task body();
    repeat (count) begin
      apb_seq_item tr = apb_seq_item::type_id::create("tr");
      start_item(tr);
      if (!tr.randomize()) `uvm_fatal("RAND", "randomization failed")
      finish_item(tr);
    end
  endtask
endclass
