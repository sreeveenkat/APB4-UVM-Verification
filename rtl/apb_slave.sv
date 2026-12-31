//-----------------------------------------------------------------------------
// APB4 slave with a 16 x 32-bit register file
//
// Register map (word aligned)
//   0x00        ID    read only, returns ID_VALUE
//   0x04        CTRL  read/write, CTRL[1:0] = number of wait states (0..3)
//   0x08-0x3C   read/write general purpose registers
//
// PSLVERR is raised for: unaligned address, unmapped address, write to ID.
// A transfer with an error does not change any register.
//-----------------------------------------------------------------------------
module apb_slave #(
  parameter int          ADDR_WIDTH = 8,
  parameter int          DATA_WIDTH = 32,
  parameter int          NUM_REGS   = 16,
  parameter logic [31:0] ID_VALUE   = 32'hA9B4_0001
) (
  input  logic                    pclk,
  input  logic                    presetn,   // asynchronous, active low
  input  logic                    psel,
  input  logic                    penable,
  input  logic                    pwrite,
  input  logic [ADDR_WIDTH-1:0]   paddr,
  input  logic [DATA_WIDTH-1:0]   pwdata,
  input  logic [DATA_WIDTH/8-1:0] pstrb,
  output logic [DATA_WIDTH-1:0]   prdata,
  output logic                    pready,
  output logic                    pslverr
);

  localparam int IDX_WIDTH = $clog2(NUM_REGS);
  localparam int ID_IDX    = 0;
  localparam int CTRL_IDX  = 1;

  logic [DATA_WIDTH-1:0] regs [1:NUM_REGS-1];
  logic [1:0]            wait_cnt;

  // Address decode
  logic [ADDR_WIDTH-3:0] word_addr;
  logic [IDX_WIDTH-1:0]  idx;
  logic                  addr_err, ro_err, access;

  assign word_addr = paddr[ADDR_WIDTH-1:2];
  assign idx       = word_addr[IDX_WIDTH-1:0];
  assign addr_err  = (paddr[1:0] != 2'b00) || (word_addr >= NUM_REGS);
  assign ro_err    = pwrite && (word_addr == ID_IDX);

  // Handshake
  assign access  = psel && penable;
  assign pready  = access && (wait_cnt >= regs[CTRL_IDX][1:0]);
  assign pslverr = pready && (addr_err || ro_err);

  // Wait state counter
  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn)               wait_cnt <= '0;
    else if (!access || pready) wait_cnt <= '0;
    else                        wait_cnt <= wait_cnt + 2'd1;
  end

  // Register write with byte strobes
  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn) begin
      for (int i = 1; i < NUM_REGS; i++) regs[i] <= '0;
    end
    else if (pready && pwrite && !pslverr) begin
      for (int b = 0; b < DATA_WIDTH/8; b++)
        if (pstrb[b]) regs[idx][8*b +: 8] <= pwdata[8*b +: 8];
    end
  end

  // Read data
  always_comb begin
    prdata = '0;
    if (psel && !pwrite && !addr_err)
      prdata = (idx == ID_IDX) ? ID_VALUE : regs[idx];
  end

endmodule
