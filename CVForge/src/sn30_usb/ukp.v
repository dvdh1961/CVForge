// Primer 25K port adapted to Verilog 2001 for Gowin EDA.
// Modified for this Primer 25K wired DualShock 4 profile.
// ---------------------------------------------------------------------------
// Copyright 2023 nand2mario
// Copyright 2026 Mateusz Nalewajski
// Copyright 2026 Alastair M. Robinson
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//
// SPDX-License-Identifier: Apache-2.0
// ---------------------------------------------------------------------------

// Changes by AMR, Nov/Dec 26.
//   Allowed multiple ports to be serviced by one instance
//   Increased opcode width to 8 bits
//   Duplicated W register, one per port
//   Added NEXTPORT instructions
//   Added SUB instruction used for comparing VID / PID
//   Added SETTYPE instruction to set keyboard/mouse/gamepad/x_input/arduino flags.

// UKP command sequencer supports the folowing opcodes:
//
// xx00 0000 - NOP
//
// xx00 0001 - LDI      - load the next byte into the W register
// xxxx 0010 - START    - begin a read transaction
// xxxx 0011 - OUT4     - write 2 pairs of 4 bits to the p & m lines (allows writing single-ended values)
// xxxx 0100 - unused
// xxxx 0101 - HIZ      - disable drivers
// xxxx 0110 - OUTB     - write 8 bits of differential data
// xxxx 0111 - RET      - jump to contents of the top link register, pulling contents of 2nd link register
// xxxx 1000 - CALL     - push next PC to top link register, pushing existing contents to 2nd link register
// 0ccc 1001 - Bx       - conditional branch:
//    Condition codes:
//    0 : BE     -  error (eop, connected && !di, !FULL_SPEED && |dpi
//    1 : BC     -  connected
//    2 : NAK    -  nak received
//    3 : STALL  -  stall received
//    4 : NZ     -  W register is non-zero
//    5 : Z      -  W regsiter is zero
//    6 : Full speed
//    7 : JMP    -  always branch
// xxxx 1010 - OUTR     - send a byte selected by the next instruction byte
// xxxx 1011 - DEC      - reduce W register by 1
// xxxx 1100 - SAVE     - Save an incoming data word to register n
// 0001 1101 - IN_STATUS - receive an empty DATA packet for control status
// xxxx 1110 - WAIT     - Wait for the next frame interval
// xxxx 1111 - LOAD     - Load the contents of register n

// xx01 0000 - NEXTPORT
// xx01 0001 - SETCONNECT - low bit to port's "connected" flag.
// xx10 0001 - SUB      - subtract literal value from W
// xx11 0001 - SETTYPE  - store literal value to the port's type register


`default_nettype none
`timescale 1ns / 1ps

module ukp #(
  parameter PORTS = 2,
  parameter FULL_SPEED = 1
) (
  input wire clk,
  input wire reset,

  input  wire [PORTS-1:0] usb_dm_i, usb_dp_i, // USB D- and D+
  output wire [PORTS-1:0] usb_dm_o, usb_dp_o, // USB D- and D+
  output wire [PORTS-1:0] usb_oe,             // USB OE

  output reg  ukprdy,   // data frame is outputing
  output reg  ukpstb,   // strobe for a byte within the frame
  output reg  ukpstart, // marks start of read transaction
  output reg  [7:0] ukpdat,   // output data when ukpstb = 1

  output reg  [2:0] addra,
  output reg  [2:0] addrb,
  output reg  save,
  output wire [7:0] save_w,
  output reg  load,
  input  wire [7:0] load_data,

  output wire [2:0] debug_stage,
  output wire [3:0] hub_port_debug,
  output wire [55:0] hub_port_matrix,
  output wire [79:0] hub_trace,
  output wire [1:0] hub_ls_setup_misses,
  output wire [11:0] hub_ls_extra,
  output wire [11:0] rom_addr,
  output wire [447:0] hid_monitor,
  output wire [3:0] game_active,
  output wire [51:0] game_pads,
  output wire [9:0] hid_discovery,
  input  wire [7:0] rom_dout,
  output wire     rom_en,

  output reg  [PORTS-1:0] connected,
  output reg [PORTS*3-1:0] typ,
  output reg  [PORTS-1:0] full_speed,
  output wire [PORTS-1:0] connerr,
  output wire busy,
  output reg [0:0] port
);

// input filter parameters
localparam RX_FILTER  = 3;  // last 3 samples
localparam EOP_FILTER = 3;
localparam SUM_WIDTH  = 3;  // +/- 3 range

wire [3:0] inst;
wire [3:0] inst_high;
wire     polarity;
wire     sample;
wire     transmission;
wire     data01;
wire     payload;
wire     di;
wire     dbit;
wire     timing_0, timing_1, timing_rx;

reg  [7:0] insth;  // current instruction
reg  [7:0] wk [PORTS-1:0];  // W register
// Microcode loads W before the packet and leaves it stable through transmission.
wire [7:0] tx_value = wk[port];
assign save_w = tx_value;
wire [10:0] poll_token = {tx_value[3:0], 7'd1};

// SET_PROTOCOL(boot) has only one variable byte, wIndex[7:0].
// The CRC16 for interface 0 is e0c6. Each mask is the CRC change
// caused by flipping one bit of the interface number.
wire [15:0] protocol_crc =
    16'he0c6 ^ ({16{tx_value[0]}} & 16'hfc01)
             ^ ({16{tx_value[1]}} & 16'hb801)
             ^ ({16{tx_value[2]}} & 16'h3001)
             ^ ({16{tx_value[3]}} & 16'h6002)
             ^ ({16{tx_value[4]}} & 16'hc004)
             ^ ({16{tx_value[5]}} & 16'hc00b)
             ^ ({16{tx_value[6]}} & 16'hc015)
             ^ ({16{tx_value[7]}} & 16'hc029);

// Interrupt polls always use USB address 1.
function automatic [4:0] token_crc5(input [3:0] endpoint);
  case (endpoint)
    4'h0: token_crc5 = 5'h1d;
    4'h1: token_crc5 = 5'h0b;
    4'h2: token_crc5 = 5'h18;
    4'h3: token_crc5 = 5'h0e;
    4'h4: token_crc5 = 5'h17;
    4'h5: token_crc5 = 5'h01;
    4'h6: token_crc5 = 5'h12;
    4'h7: token_crc5 = 5'h04;
    4'h8: token_crc5 = 5'h09;
    4'h9: token_crc5 = 5'h1f;
    4'ha: token_crc5 = 5'h0c;
    4'hb: token_crc5 = 5'h1a;
    4'hc: token_crc5 = 5'h03;
    4'hd: token_crc5 = 5'h15;
    4'he: token_crc5 = 5'h06;
    4'hf: token_crc5 = 5'h10;
    default: token_crc5 = 0;
  endcase
endfunction

reg  [7:0] sb;  // out value
reg  [2:0] sadr;  // out4 / outb write ptr
reg  [7:0] data;  // received data
reg  [2:0] nrztxct, nrzrxct;  // NRZI trans/recv count for bit stuffing
reg  [9:0] bitaddr;
reg long_report;
reg [9:0] long_remaining;
reg  [2:0] timing;  // T register (0~7)
reg  [2:0] prescaler;  // clock prescaler for low-speed
reg [15:0] interval = 1;  // frame interval counter
reg  [7:0] delay    = 1;  // inter-packet delay counter
reg  [9:0] conct [PORTS-1:0];  // watchdog counter

reg [1:0] ug, up, um;
reg eop, did, dis, cond, eot, nak, stall;

reg [RX_FILTER-1:0] dpi, dmi;

reg signed [SUM_WIDTH-1:0] dsum, sum;

reg [4:0] state, state_next;
reg [11:0] pc, pc_next;
reg [3:0] pc_step;
reg pc_override;
reg [11:0] wpc [0:1];

`ifdef VERILATOR
wire interval_frame = interval == 30;
`else
wire interval_frame = interval == (FULL_SPEED ? 60000 : 12000) / PORTS;
`endif

`ifdef VERILATOR
wire timeout = 0;
`else
wire timeout = delay >= (FULL_SPEED && full_speed[port] && !hub_bit_slow ? 90 : 144);  // 18 x bit time
`endif

wire hub_phy_fast = FULL_SPEED && full_speed[port] && !hub_bit_slow;
assign polarity = full_speed[port];

//input mux
wire usb_dm_in = usb_dm_i[port];
wire usb_dp_in = usb_dp_i[port];

// Output mux
genvar p;
generate
for (p=0;p<PORTS;p = p + 1) begin : phyloop
  assign usb_dp_o[p] = up[p];
  assign usb_dm_o[p] = um[p];
  assign usb_oe[p]   = ug[p];
  assign connerr[p] = (&conct[p]) && (di || connected[p]);
end
endgenerate

integer i;

always @(*) begin
  sum = 0;

  for (i = 0; i < RX_FILTER; i = i + 1)
    sum = sum
      + {{(SUM_WIDTH-1){1'b0}}, dpi[i]}
      - {{(SUM_WIDTH-1){1'b0}}, dmi[i]};
end

always @(posedge clk) begin
  dpi <= {dpi[RX_FILTER-2:0], usb_dp_in};
  dmi <= {dmi[RX_FILTER-2:0], usb_dm_in};

  dsum <= sum;
  eop  <= dpi[EOP_FILTER-1:0] == dmi[EOP_FILTER-1:0];
end

assign di   = (dsum < 0) ^ polarity;
assign dbit = sb[7 - sadr[2:0]];
wire tx_stuff = ug[port] && nrztxct == 6;
wire status_rx = insth == 8'h1d;
reg status_data1;

// state machine
localparam S_OPCODE = 0;
localparam S_SYNC   = 1;
localparam S_WAIT   = 2;
localparam S_LDI0   = 3;
localparam S_BX     = 4;
localparam S_B0     = 5;
localparam S_HIZ    = 6;
localparam S_RX0    = 7;
localparam S_RX1    = 8;
localparam S_TX0    = 9;
localparam S_TX2    = 10;
localparam S_SAVE0  = 11;
localparam S_SAVE1  = 12;
localparam S_LOAD0  = 13;
localparam S_LOAD1  = 14;
localparam S_LOAD2  = 15;

assign inst     = rom_dout[3:0];
assign inst_high= rom_dout[7:4];
assign rom_addr = pc_next;

// CVForge hub-port probe: USB Lab, only registers, no additional BSRAM.
reg [2:0] hub_probe_stage = 0;
reg [10:0] hub_frame = 0;
reg [7:0] hub_rx_pid, hub_rx_count;
reg [63:0] hub_rx_bytes;
reg [15:0] hub_rx_crc;
reg hub_rx_end;
reg [7:0] hub_port_count;
reg hub_saved_connected, hub_saved_change;
reg [2:0] hub_port_sel;
reg [3:0] hub_in_tries;
reg hub_child_ls, hub_bit_slow;
reg hub_ls_first_bit;
reg [3:0] hub_trace_step;
reg [7:0] hub_rx_sync;
reg hub_rx_started, hub_rx_timeout;
reg [79:0] hub_trace_saved;
reg [5:0] hub_ls_status_retries;
reg [1:0] hub_ls_addr_tries;
reg [1:0] hub_ls_addr_report;
reg [1:0] hub_ls_profile, hub_ls_profile_report;
reg [2:0] hub_ls_desc_misses;
reg [4:0] hub_ls_in_misses;
reg [1:0] hub_ls_addr0_test;
assign hub_ls_extra={hub_ls_profile_report,hub_ls_desc_misses,hub_ls_in_misses,hub_ls_addr0_test};
assign hub_ls_setup_misses=hub_ls_addr_report;
assign hub_trace = {hub_trace_saved[79:6],hub_ls_status_retries};
reg [12:0] hub_port_bits1, hub_port_bits2, hub_port_bits3, hub_port_bits4;
reg [3:0] hub_handled;
reg [5:0] hid_scan_rounds;
reg root_known, root_direct;
reg hub_live; // enumeration completed once; bank 0 can now perform maintenance
wire [2:0] hid_enum_count={2'b0,hub_port_bits1[12]}+{2'b0,hub_port_bits2[12]}+
                         {2'b0,hub_port_bits3[12]}+{2'b0,hub_port_bits4[12]};
assign hid_discovery={pc[11],hid_enum_count,hid_scan_rounds};
wire [3:0] hub_port_limit = hub_port_count >= 4 ? 4'd4 : hub_port_count[3:0];
assign hub_port_matrix = {hub_port_limit,hub_port_bits4,hub_port_bits3,hub_port_bits2,hub_port_bits1};
reg [7:0] hub_port_crc;
always @* begin
    case ({hub_port_sel,rom_dout[4:0]})
      8'h28: hub_port_crc = 8'hce;
      8'h29: hub_port_crc = 8'h4d;
      8'h2a: hub_port_crc = 8'hf6;
      8'h2b: hub_port_crc = 8'ha5;
      8'h2c: hub_port_crc = 8'hce;
      8'h2d: hub_port_crc = 8'h81;
      8'h2e: hub_port_crc = 8'hef;
      8'h2f: hub_port_crc = 8'hd1;
      8'h30: hub_port_crc = 8'hee;
      8'h31: hub_port_crc = 8'h55;
      8'h32: hub_port_crc = 8'hed;
      8'h33: hub_port_crc = 8'h14;
      8'h34: hub_port_crc = 8'h02;
      8'h35: hub_port_crc = 8'heb;
      8'h36: hub_port_crc = 8'h16;
      8'h37: hub_port_crc = 8'ha8;
      8'h48: hub_port_crc = 8'hce;
      8'h49: hub_port_crc = 8'h09;
      8'h4a: hub_port_crc = 8'hf6;
      8'h4b: hub_port_crc = 8'he1;
      8'h4c: hub_port_crc = 8'hce;
      8'h4d: hub_port_crc = 8'hc5;
      8'h4e: hub_port_crc = 8'hef;
      8'h4f: hub_port_crc = 8'h95;
      8'h50: hub_port_crc = 8'hee;
      8'h51: hub_port_crc = 8'h11;
      8'h52: hub_port_crc = 8'hed;
      8'h53: hub_port_crc = 8'h50;
      8'h54: hub_port_crc = 8'h03;
      8'h55: hub_port_crc = 8'hea;
      8'h56: hub_port_crc = 8'hc7;
      8'h57: hub_port_crc = 8'h50;
      8'h68: hub_port_crc = 8'hcf;
      8'h69: hub_port_crc = 8'hf5;
      8'h6a: hub_port_crc = 8'hf7;
      8'h6b: hub_port_crc = 8'h1d;
      8'h6c: hub_port_crc = 8'hcf;
      8'h6d: hub_port_crc = 8'h39;
      8'h6e: hub_port_crc = 8'hee;
      8'h6f: hub_port_crc = 8'h69;
      8'h70: hub_port_crc = 8'hef;
      8'h71: hub_port_crc = 8'hed;
      8'h72: hub_port_crc = 8'hec;
      8'h73: hub_port_crc = 8'hac;
      8'h74: hub_port_crc = 8'h04;
      8'h75: hub_port_crc = 8'heb;
      8'h76: hub_port_crc = 8'h70;
      8'h77: hub_port_crc = 8'h28;
      8'h88: hub_port_crc = 8'hce;
      8'h89: hub_port_crc = 8'h81;
      8'h8a: hub_port_crc = 8'hf6;
      8'h8b: hub_port_crc = 8'h69;
      8'h8c: hub_port_crc = 8'hce;
      8'h8d: hub_port_crc = 8'h4d;
      8'h8e: hub_port_crc = 8'hef;
      8'h8f: hub_port_crc = 8'h1d;
      8'h90: hub_port_crc = 8'hee;
      8'h91: hub_port_crc = 8'h99;
      8'h92: hub_port_crc = 8'hed;
      8'h93: hub_port_crc = 8'hd8;
      8'h94: hub_port_crc = 8'h05;
      8'h95: hub_port_crc = 8'hea;
      8'h96: hub_port_crc = 8'ha1;
      8'h97: hub_port_crc = 8'hd0;
      default: hub_port_crc=0;
    endcase
end
reg [3:0] hub_scan_green;
assign hub_port_debug = hub_scan_green;
function [15:0] hub_crc16_byte;
  input [15:0] old_crc;
  input [7:0] val;
  integer n;
  reg [15:0] c;
  begin
    c = old_crc;
    for(n=0; n<8; n=n+1)
      c = (c >> 1) ^ ((c[0] ^ val[n]) ? 16'ha001 : 16'h0000);
    hub_crc16_byte = c;
  end
endfunction
function [4:0] hub_frame_crc5;
  input [10:0] val;
  integer n;
  reg [4:0] c;
  begin
    c=5'h1f;
    for(n=0; n<11; n=n+1)
      c=(c >> 1) ^ ((c[0] ^ val[n]) ? 5'h14 : 5'h00);
    hub_frame_crc5=~c;
  end
endfunction

wire hub_rx_data = hub_rx_pid == 8'hc3 || hub_rx_pid == 8'h4b;
wire hub_rx_good_data = hub_rx_end && hub_rx_data &&
                        hub_rx_count >= 2 && hub_rx_crc == 16'hb001;
wire [7:0] hub_rx_type = !hub_rx_end ? 8'd0 :
    hub_rx_good_data ? (hub_rx_pid == 8'h4b ? 8'd5 : 8'd4) :
    hub_rx_count != 0 ? 8'd0 :
    hub_rx_pid == 8'hd2 ? 8'd1 :
    hub_rx_pid == 8'h5a ? 8'd2 :
    hub_rx_pid == 8'h1e ? 8'd3 : 8'd0;

wire hub_mps_valid = hub_rx_bytes[63:56] == 8'd8 ||
                     hub_rx_bytes[63:56] == 8'd16 ||
                     hub_rx_bytes[63:56] == 8'd32 ||
                     hub_rx_bytes[63:56] == 8'd64;
wire hub_dev_desc = hub_rx_type == 5 && hub_rx_count == 10 &&
                    hub_rx_bytes[15:0] == 16'h0112 && hub_mps_valid;
wire hub_valid_port_status = hub_rx_type==5 && hub_rx_count==6;
// Low nine display bits: valid, power, connection, change, enable,
 // reset, low speed, high speed, overcurrent. Error is bit 9.
wire [8:0] hub_status_bits = {hub_rx_bytes[3], hub_rx_bytes[10], hub_rx_bytes[9],
    hub_rx_bytes[4], hub_rx_bytes[1], hub_rx_bytes[16], hub_rx_bytes[0],
    hub_rx_bytes[8], 1'b1};
wire hub_port_reset_enabled = hub_rx_bytes[1:0]==2'b11 && !hub_rx_bytes[4];
wire [3:0] hub_scan_result = (rom_dout==14 && hub_port_reset_enabled) ? 4'd6 :
                              hub_rx_bytes[0] ? 4'd5 : hub_rx_bytes[8] ? 4'd4 : 4'd3;
// Second-bank HID probe. Keep only the current EP0 packet and the first
// eight bytes of each live interrupt report. No report-layout guesses.
reg [511:0] hid_buf;
reg [6:0] hid_ep0_mps[0:3], hid_ep_mps[0:3];
reg [1:0] hid_profiles[0:3];
reg [7:0] hid_flags[0:3], hid_eps[0:3], hid_intervals[0:3], hid_lengths[0:3], hid_due[0:3];
reg [15:0] hid_counts[0:3];
reg [63:0] hid_reports[0:3];
reg [12:0] game_state[0:3];
reg [3:0] hid_poll_toggle;
// Per-port LS recovery budget. Learn the last working PRE profile; retain it
// across a physical reconnect, but keep HID state separate.
reg [1:0] ls_retry_count[0:3],ls_good_pre[0:3];
reg [3:0] ls_retry_pending;
wire [1:0] hid_slot=hub_port_sel[1:0]-2'd1;
wire [12:0] hid_port_status=hub_port_sel==1?hub_port_bits1:
                            hub_port_sel==2?hub_port_bits2:
                            hub_port_sel==3?hub_port_bits3:hub_port_bits4;
reg hid_mode_poll,hid_mode_write,hid_expected;
reg [6:0] hid_cursor;
reg [8:0] hid_total;
reg [7:0] hid_dlen,hid_dpos,hid_dtype;
reg [15:0] hid_declared;
reg [7:0] hid_config;
reg hid_parse_bad,hid_config_header,hid_current_hid,hid_alt0;
reg [7:0] hid_ep_tmp,hid_attr_tmp;
reg [15:0] hid_mps_tmp;
reg [7:0] hid_found_ep,hid_found_interval;
reg [6:0] hid_found_mps;
wire [7:0] hid_payload_size=hub_rx_count>=2?hub_rx_count-8'd2:8'd0;
wire [7:0] hid_parse_byte=hid_buf[hid_cursor[5:0]*8+:8];
wire [6:0] hid_limit=hid_mode_poll?hid_ep_mps[hid_slot]:hid_ep0_mps[hid_slot];
wire hid_packet_good=hub_rx_good_data && hub_rx_sync==8'h80 &&
    hid_payload_size<=hid_limit && (!hid_mode_write || (hub_rx_pid==8'h4b && hid_payload_size==0));
wire hid_new_data=hid_packet_good && (hub_rx_pid==8'h4b)==(hid_mode_poll?hid_poll_toggle[hid_slot]:hid_expected);
wire [10:0] hid_token={hid_eps[hid_slot][3:0],4'b0,hub_port_sel+3'd1};
// Address 5 fits in 3 bits; endpoint and USB address are packed separately.
wire [15:0] hid_cfg_crc=16'hf426 ^ ({16{hid_config[0]}} & 16'hd101) ^ ({16{hid_config[1]}} & 16'he201) ^ ({16{hid_config[2]}} & 16'h8401) ^ ({16{hid_config[3]}} & 16'h4801) ^ ({16{hid_config[4]}} & 16'h9002) ^ ({16{hid_config[5]}} & 16'h6007) ^ ({16{hid_config[6]}} & 16'hc00e) ^ ({16{hid_config[7]}} & 16'hc01f);
wire hid_cmd=state==S_LDI0 && insth==8'he4;
// Re-read actual hub status even for previously configured ports.
// Reconnect without a sampled disconnect is detected from C_PORT_CONNECTION
// or a newly disabled port. Invalidate only the selected logical slot.
wire hub_refresh=state==S_LDI0 && insth==8'h04 && rom_dout==18 &&
                 hub_valid_port_status && hub_live && hub_port_sel>=1 && hub_port_sel<=4;
wire hub_new_connection=hub_refresh && (!hub_rx_bytes[0] || hub_rx_bytes[16]);
wire hub_forget=hub_refresh && (!hub_rx_bytes[0] || hub_rx_bytes[16] ||
                 (hid_port_status[12] && !hub_rx_bytes[1]) || ls_retry_pending[hid_slot]);
wire [2:0] ls_seed_sum={1'b0,ls_good_pre[hid_slot]}+{1'b0,ls_retry_count[hid_slot]};
wire [1:0] ls_seed=ls_seed_sum>=3 ? ls_seed_sum-3'd3 : ls_seed_sum[1:0];
// A config transfer may fail after address assignment. A reset of just this
// port starts a fresh control transfer; never retry a protocol STALL.
wire ls_cfg_failed=hid_cmd && rom_dout==7 && hub_child_ls && hub_rx_type!=3;
// Also recover from a failed LS address transaction on hotplug, even
// if this was the first attempt. The failed child was disabled first.
wire ls_retry_enum_failed=state==S_LDI0 && insth==8'h74 && rom_dout==4 &&
                          hub_live && hid_port_status[6] &&
                          !(hub_trace_saved[79] && hub_trace_saved[78:76]==hub_port_sel &&
                            hub_trace_saved[8:6]==3);

wire [12:0] decoded_pad;
primer25k_pad_decode decode(.report(hub_rx_bytes[55:0]), .length(hid_payload_size),
                          .low_speed(hub_child_ls), .pad(decoded_pad));
genvar h;
generate for(h=0;h<4;h=h+1) begin:HID_MON
  assign game_active[h]=hid_flags[h][1] && hid_flags[h][2] && !hid_flags[h][4];
  assign game_pads[h*13+:13]=game_state[h];
  assign hid_monitor[h*112+:112]={ls_retry_pending[h],ls_retry_count[h],hid_flags[h][4:0],hid_eps[h],hid_intervals[h],
                                  hid_lengths[h],hid_counts[h],hid_reports[h]};
end endgenerate
integer hi;
always @(posedge clk) begin
  if(reset) begin
    hid_mode_poll<=0;hid_mode_write<=0;hid_expected<=1;
    hid_cursor<=0;hid_total<=0;hid_dlen<=0;hid_dpos<=0;hid_dtype<=0;
    hid_declared<=0;hid_config<=0;hid_parse_bad<=0;hid_config_header<=0;
    hid_current_hid<=0;hid_alt0<=0;hid_ep_tmp<=0;hid_attr_tmp<=0;hid_mps_tmp<=0;
    hid_found_ep<=0;hid_found_interval<=0;hid_found_mps<=0;
    hid_poll_toggle<=0;ls_retry_pending<=0;
    for(hi=0;hi<4;hi=hi+1) begin
      ls_retry_count[hi]<=0;ls_good_pre[hi]<=0;
      hid_ep0_mps[hi]<=8;hid_ep_mps[hi]<=0;hid_profiles[hi]<=0;
      hid_flags[hi]<=0;hid_eps[hi]<=0;hid_intervals[hi]<=0;hid_lengths[hi]<=0;
      hid_due[hi]<=0;hid_counts[hi]<=0;hid_reports[hi]<=0;game_state[hi]<=0;
    end
  end else begin
    // Capture data only for use after the packet CRC has been validated.
    if(sample && hub_rx_data && bitaddr>=24 && bitaddr[2:0]==0 && nrzrxct!=6 && hub_rx_count<64)
      hid_buf[hub_rx_count[5:0]*8+:8]<=data;
    if(state==S_LDI0 && insth==8'h04 && rom_dout==15 && hub_dev_desc && hub_port_sel>=1 && hub_port_sel<=4)
      hid_ep0_mps[hid_slot]<=hub_rx_bytes[62:56];
    if(state==S_LDI0 && insth==8'h74 && rom_dout==3 && hub_port_sel>=1 && hub_port_sel<=4)
      hid_profiles[hid_slot]<=hub_ls_profile;
    if(state==S_OPCODE && rom_dout==8'h14)
      for(hi=0;hi<4;hi=hi+1) if(hid_due[hi]!=0) hid_due[hi]<=hid_due[hi]-1'b1;
    if(hub_new_connection) ls_retry_count[hid_slot]<=0;
    if(hub_forget) ls_retry_pending[hid_slot]<=0;
    if((ls_cfg_failed || ls_retry_enum_failed) && ls_retry_count[hid_slot]<2) begin
      ls_retry_pending[hid_slot]<=1;
      ls_retry_count[hid_slot]<=ls_retry_count[hid_slot]+1'b1;
    end
    if(hid_cmd && hub_child_ls && (rom_dout==6 ||
       (rom_dout==5 && (hid_packet_good || hub_rx_type==2))))
      ls_good_pre[hid_slot]<=hub_ls_profile;

    if(hub_forget) begin
      hid_ep0_mps[hid_slot]<=8;hid_ep_mps[hid_slot]<=0;hid_profiles[hid_slot]<=0;
      hid_flags[hid_slot]<=0;hid_eps[hid_slot]<=0;hid_intervals[hid_slot]<=0;
      hid_lengths[hid_slot]<=0;hid_due[hid_slot]<=0;hid_counts[hid_slot]<=0;
      hid_reports[hid_slot]<=0;hid_poll_toggle[hid_slot]<=0;game_state[hid_slot]<=0;
    end
    if(hid_cmd) case(rom_dout)
      0: begin // begin descriptor read
        hid_mode_poll<=0;hid_mode_write<=0;hid_expected<=1;
        hid_cursor<=0;hid_total<=0;hid_dlen<=0;hid_dpos<=0;hid_dtype<=0;
        hid_declared<=0;hid_config<=0;hid_parse_bad<=0;hid_config_header<=0;
        hid_current_hid<=0;hid_alt0<=0;hid_ep_tmp<=0;hid_attr_tmp<=0;hid_mps_tmp<=0;
        hid_found_ep<=0;hid_found_interval<=0;hid_found_mps<=0;
      end
      1: begin hid_cursor<=0;hid_expected<=~hid_expected;end
      2: begin // parse a single confirmed payload byte; descriptors can cross packets
        hid_cursor<=hid_cursor+1'b1;
        if(hid_total>=255)hid_parse_bad<=1;
        else hid_total<=hid_total+1'b1;
        if(hid_dpos==0) begin
          hid_dlen<=hid_parse_byte;
          hid_dpos<=1;
          if(hid_parse_byte<2)hid_parse_bad<=1;
        end else begin
          if(hid_dpos==1)begin
            hid_dtype<=hid_parse_byte;
            if(hid_total==1)begin
              if(hid_parse_byte==2 && hid_dlen>=9)hid_config_header<=1;
              else hid_parse_bad<=1;
            end
            if(hid_parse_byte==4)begin hid_current_hid<=0;hid_alt0<=0;end
            if((hid_parse_byte==4 && hid_dlen<9)||(hid_parse_byte==5 && hid_dlen<7))hid_parse_bad<=1;
          end
          if(hid_dtype==2 && hid_total<9)case(hid_dpos)
            2:hid_declared[7:0]<=hid_parse_byte;
            3:hid_declared[15:8]<=hid_parse_byte;
            5:hid_config<=hid_parse_byte;
            default:;
          endcase
          if(hid_dtype==4)case(hid_dpos)
            3:hid_alt0<=hid_parse_byte==0;
            5:hid_current_hid<=hid_parse_byte==3 && hid_alt0;
            default:;
          endcase
          if(hid_dtype==5)case(hid_dpos)
            2:hid_ep_tmp<=hid_parse_byte;
            3:hid_attr_tmp<=hid_parse_byte;
            4:hid_mps_tmp[7:0]<=hid_parse_byte;
            5:hid_mps_tmp[15:8]<=hid_parse_byte;
            6:if(hid_found_ep==0 && hid_current_hid && hid_ep_tmp[7] &&
                 hid_ep_tmp[6:4]==0 && hid_ep_tmp[3:0]!=0 &&
                 hid_attr_tmp[1:0]==3 && hid_mps_tmp!=0 &&
                 hid_mps_tmp<=(hub_child_ls?16'd8:16'd64))begin
                hid_found_ep<=hid_ep_tmp;hid_found_mps<=hid_mps_tmp[6:0];
                hid_found_interval<=hid_parse_byte==0?8'd1:hid_parse_byte;
              end
            default:;
          endcase
          if(hid_dpos+1'b1==hid_dlen)hid_dpos<=0;
          else hid_dpos<=hid_dpos+1'b1;
        end
      end
      3:begin // successfully completed configuration descriptor control read
        hid_flags[hid_slot][0]<=1;
        hid_eps[hid_slot]<=hid_found_ep;hid_intervals[hid_slot]<=hid_found_interval;
        hid_ep_mps[hid_slot]<=hid_found_mps;hid_mode_write<=1;hid_expected<=1;
      end
      4:begin // one interrupt polling slot
        hid_mode_poll<=1;hid_mode_write<=0;
        hid_due[hid_slot]<=hid_intervals[hid_slot]<(hid_port_status[6]?8'd10:8'd1)
                            ?(hid_port_status[6]?8'd10:8'd1):hid_intervals[hid_slot];
      end
      5:begin // commit only new, valid data. Duplicate data still got ACKed.
        if(hid_new_data)begin
          hid_poll_toggle[hid_slot]<=~hid_poll_toggle[hid_slot];
          hid_lengths[hid_slot]<=hid_payload_size;
          hid_counts[hid_slot]<=hid_counts[hid_slot]+1'b1;
          hid_flags[hid_slot][2]<=1;
          game_state[hid_slot]<=decoded_pad;
          // Do not display stale bytes past short payloads.
          hid_reports[hid_slot]<=hub_rx_bytes &
            (hid_payload_size>=8?64'hffffffffffffffff:
             (64'h1 << (hid_payload_size*8))-1'b1);
        end
        if(hub_rx_type==3)hid_flags[hid_slot][4]<=1;
        if(hub_rx_type==0 && hub_child_ls)
          hid_profiles[hid_slot]<=hub_ls_profile==2?2'd0:hub_ls_profile+1'b1;
      end
      6:begin hid_flags[hid_slot][1]<=1;hid_poll_toggle[hid_slot]<=0;
               hid_profiles[hid_slot]<=hub_ls_profile;hid_due[hid_slot]<=0;end
      7:hid_flags[hid_slot][3]<=1;
      default:;
    endcase
  end
end
reg [7:0] hub_probe_read;
always @* begin
  hub_probe_read=0;
  case (rom_dout)
    0: hub_probe_read=hub_rx_type;
    // Device descriptor: bDeviceClass=9 for a hub.
    10: hub_probe_read={7'b0, hub_dev_desc && hub_rx_bytes[39:32]==8'h09};
    // First 8 bytes of configuration descriptor, bConfigurationValue=1.
    11: hub_probe_read={7'b0, hub_rx_type==5 && hub_rx_count==10 &&
                       hub_rx_bytes[15:0]==16'h0209 && hub_rx_bytes[47:40]==8'h01};
    // Read first seven bytes of the USB 2.0 hub descriptor.
    12: hub_probe_read={7'b0, hub_rx_type==5 && hub_rx_count==9 &&
                       hub_rx_bytes[15:8]==8'h29 && hub_rx_bytes[7:0]>=7 &&
                       hub_rx_bytes[23:16]!=0};
    // Port status: connected and powered.
    13: hub_probe_read={7'b0, hub_rx_type==5 && hub_rx_count==6 &&
                       hub_rx_bytes[0] && hub_rx_bytes[8]};
    // Port reset finished: enabled, attached, powered, not in reset.
    // Accept full- and low-speed children, not high-speed.
    14: hub_probe_read={7'b0, hub_rx_type==5 && hub_rx_count==6 &&
                       hub_rx_bytes[1:0]==2'b11 && !hub_rx_bytes[4] &&
                       hub_rx_bytes[8] && !hub_rx_bytes[10]};
    15: hub_probe_read={7'b0, hub_dev_desc};
    // Zero-length DATA1 for control-write status phase, CRC checked.
    17: hub_probe_read={7'b0, hub_rx_type==5 && hub_rx_count==2};
    18: hub_probe_read={7'b0, hub_valid_port_status};
    19: hub_probe_read={7'b0, hub_saved_connected};
    20: hub_probe_read={7'b0, hub_port_sel>=1 && hub_port_sel<=hub_port_limit};
    24: hub_probe_read={7'b0, hub_in_tries<8};
    28: hub_probe_read={7'b0, hub_in_tries<3};
    29: hub_probe_read={7'b0, hub_ls_addr_tries<3};
    30: hub_probe_read={7'b0, hub_ls_profile==1};
    31: hub_probe_read={7'b0, hub_ls_profile==2};
    32: hub_probe_read={7'b0, hub_ls_desc_misses<6};
    25: hub_probe_read={7'b0, hub_saved_change};
    26: hub_probe_read={7'b0, hub_child_ls};
    27: hub_probe_read={7'b0, !hub_live && (hub_port_sel>=1 && hub_port_sel<=4) && hub_handled[hid_slot]};
    33:hub_probe_read={7'b0,hub_live||(hid_enum_count>=3'd2)||
       (hid_enum_count==3'd1&&hid_scan_rounds>=6'd29)};
    42:hub_probe_read={7'b0,hub_live};
    43:hub_probe_read={7'b0,(hub_port_sel>=1 && hub_port_sel<=4) && hub_handled[hid_slot]};
    44:hub_probe_read={7'b0,!root_direct && hub_frame[5:0]==0};
    46:hub_probe_read={7'b0,root_direct};
    47:hub_probe_read={7'b0,hub_child_ls && !root_direct};

    45:hub_probe_read={7'b0,ls_retry_count[hid_slot]!=0};
    34:hub_probe_read={7'b0,hid_packet_good};
    35:hub_probe_read={7'b0,hid_new_data};
    36:hub_probe_read={7'b0,hid_cursor<hid_payload_size};
    37:hub_probe_read={7'b0,hid_parse_bad||hid_payload_size<hid_ep0_mps[hid_slot]||hid_total>=255};
    38:hub_probe_read={7'b0,!hid_parse_bad&&hid_config_header&&hid_total==hid_declared&&
       hid_dpos==0&&hid_config!=0};
    39:hub_probe_read={7'b0,hid_port_status[12]&&!hid_port_status[9]&&!hid_flags[hid_slot][1]&&!hid_flags[hid_slot][3]};
    41:hub_probe_read={7'b0,hid_found_ep!=0};
    40:hub_probe_read={7'b0,hid_flags[hid_slot][1]&&!hid_flags[hid_slot][4]&&hid_due[hid_slot]==0};
    default: ;
  endcase
end

always @(posedge clk) begin
  if (reset) begin
    hub_probe_stage <= 0;
    hub_frame <= 0;
    hub_port_count <= 0;
    root_known <= 0; root_direct <= 0;
    hub_saved_connected <= 0;
    hub_saved_change <= 0;
    hub_port_sel <= 1;
    hub_in_tries <= 0;
    hub_child_ls <= 0;
    hub_bit_slow <= 0;
    hub_trace_step <= 0;
    hub_trace_saved <= 0;
    hub_ls_status_retries <= 0;
    hub_ls_addr_tries <= 0;
    hub_ls_addr_report <= 0;
    hub_ls_profile <= 0;
    hub_ls_profile_report <= 0;
    hub_ls_desc_misses <= 0;
    hub_ls_in_misses <= 0;
    hub_ls_addr0_test <= 0;
    hub_handled <= 0;
    hid_scan_rounds <= 0;
    hub_live <= 0;
    hub_port_bits1 <= 0;
    hub_port_bits2 <= 0;
    hub_port_bits3 <= 0;
    hub_port_bits4 <= 0;
    hub_scan_green <= 0;
  end else begin
    if(pc[11]) hub_live<=1;
    if(hub_forget) begin
      hub_handled[hid_slot]<=0;
      case(hub_port_sel)
        1:hub_port_bits1[12:9]<=0;
        2:hub_port_bits2[12:9]<=0;
        3:hub_port_bits3[12:9]<=0;
        4:hub_port_bits4[12:9]<=0;
        default:;
      endcase
      if(hub_trace_saved[79] && hub_trace_saved[78:76]==hub_port_sel) hub_trace_saved<=0;
    end
    if (state == S_LDI0 && insth == 8'h04) begin
      if (rom_dout == 15 && hub_dev_desc && !root_known) begin
        root_known <= 1;
        root_direct <= hub_rx_bytes[39:32] != 8'h09;
        if (hub_rx_bytes[39:32] != 8'h09) begin
          hub_port_count <= 1;
          hub_port_bits1[8:0] <= {2'b0,!full_speed[port],1'b0,1'b1,1'b0,3'b111};
          hub_child_ls <= !full_speed[port];
        end
      end
      if (rom_dout==33) begin
        if(hid_enum_count==0) hid_scan_rounds<=0;
        else hid_scan_rounds<=hid_scan_rounds+1'b1; // wrap 00..3F, live heartbeat
      end
      if (rom_dout == 12 && hub_probe_read == 1)
        hub_port_count <= hub_rx_bytes[23:16];
      if ((rom_dout == 18 || rom_dout == 14) && hub_valid_port_status) begin
        if (rom_dout == 14 && hub_probe_read == 1) hub_child_ls <= hub_rx_bytes[9];
        if (rom_dout == 18) begin
          hub_saved_connected <= hub_rx_bytes[0];
          hub_saved_change <= hub_rx_bytes[16];
        end
        // Sticky C_PORT_CONNECTION; the other fields reflect latest valid reply.
        case (hub_port_sel)
          1: hub_port_bits1[8:0] <= hub_status_bits | (hub_port_bits1[3] ? 9'h008 : 9'h000);
          2: hub_port_bits2[8:0] <= hub_status_bits | (hub_port_bits2[3] ? 9'h008 : 9'h000);
          3: hub_port_bits3[8:0] <= hub_status_bits | (hub_port_bits3[3] ? 9'h008 : 9'h000);
          4: hub_port_bits4[8:0] <= hub_status_bits | (hub_port_bits4[3] ? 9'h008 : 9'h000);
          default: ;
        endcase
        if (hub_scan_green < hub_scan_result) hub_scan_green <= hub_scan_result;
      end
    end
    if (state == S_LDI0 && insth == 8'h34) begin
      hub_port_sel <= rom_dout==0 ? hub_port_sel+1'b1 : rom_dout[2:0];
      hub_saved_connected <= 0;
      hub_saved_change <= 0;
    end
    if (state == S_LDI0 && insth == 8'h44 && (rom_dout[0] || !hub_live || !hub_handled[hid_slot] || hid_flags[hid_slot][1])) begin
      case (hub_port_sel)
        1: hub_port_bits1[9] <= rom_dout[0];
        2: hub_port_bits2[9] <= rom_dout[0];
        3: hub_port_bits3[9] <= rom_dout[0];
        4: hub_port_bits4[9] <= rom_dout[0];
        default: ;
      endcase
    end
    if (state == S_LDI0 && insth == 8'h74) begin
      case (hub_port_sel)
        1: begin
          case (rom_dout)
            1: hub_port_bits1[10] <= 1;
            2: hub_port_bits1[11] <= 1;
            3: begin hub_port_bits1[12] <= 1; hub_handled[0] <= 1; end
            4: begin hub_handled[0] <= 1; hub_port_bits1[4] <= 0; end
            default: ;
          endcase
        end
        2: begin
          case (rom_dout)
            1: hub_port_bits2[10] <= 1;
            2: hub_port_bits2[11] <= 1;
            3: begin hub_port_bits2[12] <= 1; hub_handled[1] <= 1; end
            4: begin hub_handled[1] <= 1; hub_port_bits2[4] <= 0; end
            default: ;
          endcase
        end
        3: begin
          case (rom_dout)
            1: hub_port_bits3[10] <= 1;
            2: hub_port_bits3[11] <= 1;
            3: begin hub_port_bits3[12] <= 1; hub_handled[2] <= 1; end
            4: begin hub_handled[2] <= 1; hub_port_bits3[4] <= 0; end
            default: ;
          endcase
        end
        4: begin
          case (rom_dout)
            1: hub_port_bits4[10] <= 1;
            2: hub_port_bits4[11] <= 1;
            3: begin hub_port_bits4[12] <= 1; hub_handled[3] <= 1; end
            4: begin hub_handled[3] <= 1; hub_port_bits4[4] <= 0; end
            default: ;
          endcase
        end
        default: ;
      endcase
    end
    if (state == S_LDI0 && insth == 8'h84) hub_trace_step <= rom_dout[3:0];
    // Freeze first child failure BEFORE hub disable transfers overwrite RX.
    if (state == S_LDI0 && insth == 8'h94 && !hub_trace_saved[79])
      hub_trace_saved <= {1'b1,hub_port_sel,hub_trace_step,hub_rx_pid,hub_rx_count,
                          hub_rx_crc,hub_rx_bytes[7:0],hub_rx_sync,bitaddr,
                          hub_rx_started,hub_rx_end,hub_rx_timeout,hub_bit_slow,
                          hub_child_ls,hub_rx_type[2:0],6'b0};
    if (state == S_LDI0 && insth == 8'h64) hub_bit_slow <= rom_dout[0];
    if(hid_cmd && (rom_dout==0 || rom_dout==4)) begin
      hub_child_ls<=hid_port_status[6];
      hub_ls_profile<=hid_profiles[hid_slot];
      hub_ls_profile_report<=hid_profiles[hid_slot];
    end
    if(hid_cmd && rom_dout==8 && hub_child_ls) begin
      hub_ls_profile<=hub_ls_profile==2?2'd0:hub_ls_profile+1'b1;
      hub_ls_profile_report<=hub_ls_profile==2?2'd0:hub_ls_profile+1'b1;
    end
    if (state == S_LDI0 && insth == 8'ha4) begin
      hub_ls_addr_tries <= rom_dout==0 ? 2'd0 : hub_ls_addr_tries+1'b1;
      if(hub_child_ls) begin
        hub_ls_addr_report <= rom_dout==0 ? 2'd0 : hub_ls_addr_tries+1'b1;
        if(rom_dout==0) begin
          hub_ls_profile <= ls_seed; hub_ls_profile_report <= ls_seed;
          hub_ls_desc_misses <= 0; hub_ls_in_misses <= 0; hub_ls_addr0_test <= 0;
        end
      end
    end
    if(state == S_LDI0 && hub_child_ls) begin
      if(insth==8'hb4)
        hub_ls_desc_misses <= rom_dout==0 ? 3'd0 : hub_ls_desc_misses+1'b1;
      if(insth==8'hc4 && !(&hub_ls_in_misses))
        hub_ls_in_misses <= hub_ls_in_misses+1'b1;
      if((insth==8'ha4 || insth==8'hb4 || insth==8'hc4) && rom_dout!=0) begin
        hub_ls_profile <= hub_ls_profile==2 ? 2'd0 : hub_ls_profile+1'b1;
        hub_ls_profile_report <= hub_ls_profile==2 ? 2'd0 : hub_ls_profile+1'b1;
      end
      if(insth==8'hd4) hub_ls_addr0_test <= rom_dout[1:0];
    end
    if (state == S_LDI0 && insth == 8'h54) begin
      hub_in_tries <= rom_dout==0 ? 4'd0 : hub_in_tries+1'b1;
      if (rom_dout!=0 && hub_bit_slow && (hub_trace_step==4'd5 || hub_trace_step==4'd10)
          && !(&hub_ls_status_retries))
        hub_ls_status_retries <= hub_ls_status_retries+1'b1;
    end
    if (state == S_OPCODE && rom_dout == 8'h14)
      hub_frame <= hub_frame + 1'b1;
    if (state == S_LDI0 && insth == 8'h24 && rom_dout[2:0] > hub_probe_stage)
      hub_probe_stage <= rom_dout[2:0];
  end
  if (reset || state == S_RX0) begin
    hub_rx_pid <= 0;
    hub_rx_sync <= 0;
    hub_rx_started <= 0;
    hub_rx_timeout <= !reset && timeout;
    hub_rx_count <= 0;
    hub_rx_bytes <= 0;
    hub_rx_crc <= 16'hffff;
    hub_rx_end <= 0;
  end else if (sample) begin
    hub_rx_started <= 1;
    if (bitaddr==8) hub_rx_sync <= data;
    // At the byte boundary, data contains the preceding eight USB bits.
    if (bitaddr==16)
      hub_rx_pid <= data;
    if (hub_rx_data && bitaddr>=24 && bitaddr[2:0]==0 && nrzrxct!=6) begin
      hub_rx_crc <= hub_crc16_byte(hub_rx_crc,data);
      if (hub_rx_count != 8'hff)
        hub_rx_count <= hub_rx_count + 1'b1;
      case (hub_rx_count)
        0: hub_rx_bytes[7:0] <= data;
        1: hub_rx_bytes[15:8] <= data;
        2: hub_rx_bytes[23:16] <= data;
        3: hub_rx_bytes[31:24] <= data;
        4: hub_rx_bytes[39:32] <= data;
        5: hub_rx_bytes[47:40] <= data;
        6: hub_rx_bytes[55:48] <= data;
        7: hub_rx_bytes[63:56] <= data;
        default: ;
      endcase
    end
    if (eop)
      hub_rx_end <= 1;
  end
end
assign debug_stage=hub_probe_stage;
assign rom_en   = state_next != S_SYNC &&
                  state_next != S_WAIT &&
                  state_next != S_HIZ &&
                  state_next != S_RX0 &&
                  state_next != S_RX1 &&
                  state_next != S_TX2 &&
                  state_next != S_LOAD1 &&
                  state_next != S_LOAD2;

assign timing_0  = timing == 0 && prescaler == 0;
assign timing_1  = timing == 1 && prescaler == 0;
assign timing_rx = timing == 2 && prescaler == 0;

assign sample       = state == S_RX1 && timing_rx;
assign transmission = state == S_TX2 && timing_0;

// following flags have to be combined with sample
assign data01  = bitaddr == 16 && (data[3:0] == 4'b0011 || data[3:0] == 4'b1011);
assign payload = nrzrxct != 6 && bitaddr > 15 && !eop;

assign busy = insth[3:0] != 14;  // op!=WAIT

wire cond_op_be = eop || (connected[port] && !di) || (!FULL_SPEED && (|dpi));

// branch condition
always @(posedge clk) begin
  case (inst_high[2:0])
    0: cond = cond_op_be; // eop || (connected && !di) || (!FULL_SPEED && (|dpi));  // op=BE
    1: cond = connected[port];  // op=BC
    2: cond = nak;  // op=BNAK
    3: cond = stall;  // op=BSTALL
    4: cond = wk[port] > 0;  // op=BNZ
    5: cond = wk[port] == 0;  // op=BZ
    6: cond = !FULL_SPEED || !full_speed[port];  // op=BNF
    7: cond = 1;  // op=BJMP
    default: cond = 0;
  endcase
  if(inst != 9)
    cond = 1;
end

// state machine sequential
always @(posedge clk) begin
  state <= state_next;
  pc    <= pc_next;
end

// state machine combinational
always @(*) begin
  pc_step = 4'd1;
  pc_override = 0;
  pc_next = 0;
  if (reset || (&conct[port])) begin
    state_next = S_OPCODE;
    pc_override = 1;
    pc_next    = 0;

  end else begin
    state_next = state;


    case (state)
      S_OPCODE: begin
        case (inst)
          0: ;  // op=NOP
          1: state_next = S_LDI0;  // op=LDI, SETSTATE, SETCONNECT
          2: ;  // op=START
          3: state_next = S_TX0;  // op=OUT4
          4: if (inst_high != 1) state_next = S_LDI0; // hub probe immediate
          5: begin
            state_next = S_HIZ;
            pc_step = 4'd0;
          end  // op=HIZ
          6: state_next = S_TX0;  // op=OUTB
          7: begin pc_override = 1; pc_next = wpc[0]; end  // op=RET
          8: state_next = S_B0;  // op=CALL
          9: state_next = S_BX;  // op=BX
          10: state_next = S_TX0;  // op=OUTR
          11: ;  // op=DEC
          12: state_next = S_SAVE0;  // op=SAVE
          13: begin
            state_next = S_RX0;
            pc_step = 4'd0;
          end  // op=IN
          14: begin
            state_next = S_WAIT;
            pc_step = 4'd0;
          end  // op=WAIT
          15: state_next = S_LOAD0;  // op=LOAD
          default: ;
        endcase
      end
      S_SYNC: begin
        if (timing_1)
          state_next = S_OPCODE;
        else
          pc_step = 4'd0;
      end
      S_WAIT: begin
        if (interval_frame)
          state_next = S_OPCODE;
        else
          pc_step = 4'd0;
      end
      S_LDI0: begin
        state_next = S_OPCODE;
        if(insth==8'hf4) begin pc_override=1; pc_next={rom_dout[0],11'b0}; end
      end
      S_BX: begin
        if (cond) begin
          state_next = S_OPCODE;
          pc_override = 1;
          pc_next    = {pc[11], inst_high, inst, 3'b0};
        end else begin
          state_next = S_OPCODE;
          pc_step = 4'd1;
        end
      end
      S_B0: begin
        state_next = S_OPCODE;
        pc_override = 1;
        pc_next    = {pc[11], inst_high, inst, 3'b0};
      end
      S_RX0: begin
        // dsum == 0 is undefined
        if (!di && dsum != 0)
          state_next = S_RX1;
        else if (timeout)  // timeout
          state_next = S_SYNC;
        else
          pc_step = 4'd0;
      end
      S_HIZ: begin
        pc_step = 4'd0;
        // New bank-1 opcode: release bus and enter receive state in the
        // same cycle. No CALL/LDI delay before a fast full-speed reply.
        if (timing_0)
          state_next = insth==8'h85 ? S_RX0 : S_SYNC;
      end
      S_RX1: begin
        if (timing_rx && eop)
          state_next = S_SYNC;
        else
          pc_step = 4'd0;
      end
      S_TX0: begin
        state_next = S_TX2;
        pc_step = 4'd0;
      end
      S_TX2: begin
        if (sadr == 0 && timing_0 && !tx_stuff)
          state_next = S_OPCODE;
        else
          pc_step = 4'd0;
      end
      S_SAVE0: state_next = S_SAVE1;
      S_SAVE1: state_next = S_OPCODE;
      S_LOAD0: begin
        state_next = S_LOAD1;
        pc_step = 4'd0;
      end
      S_LOAD1: begin
        state_next = S_LOAD2;
        pc_step = 4'd0;
      end
      S_LOAD2: state_next = S_OPCODE;
      default: state_next = S_OPCODE;
    endcase
  end
  if (!pc_override)
    pc_next = pc + {8'b0, pc_step};
end

integer tp; // Timeout port

always @(posedge clk) begin
  if (reset) begin
    timing <= 0;
    prescaler <= 0;
    hub_ls_first_bit <= 0;
    bitaddr <= 0;
    long_report <= 0;
    long_remaining <= 0;
    nak <= 0;
    stall <= 1;
    eot <= 0;
    interval <= 1;
    delay <= 1;
    ukpstb <= 1'b0;
    ukprdy <= 1'b0;
    ukpstart <= 1'b0;
    port <= 0;
  end else begin
    // ensure strobe
    save <= 1'b0;
    load <= 1'b0;
    ukpstb <= 0;
    ukpstart <= 0;

    // div-5 prescaler for low-speed (60MHz -> 12MHz)
    if (FULL_SPEED && !hub_phy_fast)
      prescaler <= (prescaler == 4) ? 0 : prescaler + 1;
    else
      prescaler <= 0;

    // oversampling - 8 for low-speed, 5 for high-speed
    // dsum == 0 is undefined
    did <= di;
    if (!ug[port] && did != di && dsum != 0)
      timing <= 1;
    else if (prescaler == 0) begin
      timing <= timing + 1;

      if (hub_phy_fast && timing == 4)
        timing <= 0;
    end

    // framing
    if (interval_frame)
      interval <= 1;
    else
      interval <= interval + 1;

    // inter-packet delay
    if (!timeout && prescaler == 0)
      delay <= delay + 1;

    // The branch flag nak persists across NEXTPORT. Only the PID sample
    // belongs to the port that received the handshake.
    if ((state==S_OPCODE && rom_dout==8'h14) || ukpstb || (connected[port] && sample && bitaddr == 16 && data[3:0] == 4'ha))
      conct[port] <= 0;
    else if (interval_frame)
      conct[port] <= conct[port] + 1;

    // state machine register outputs
    case (state)
      S_OPCODE: begin
        insth <= {inst_high,inst};
        case (inst)
          0: begin  // op=NOP, NEXTPORT
            case (inst_high[1:0])
              2'b00: ;      // NOP
              2'b01: begin  // NEXTPORT
                if (port == (PORTS-1))
                  port <= 0;
                else
                  port <= port + 1;
              end
              default: ;
            endcase
          end
          1: ;  // op=LDI
          2: begin
            ukpstart <= 1;
          end  // op=START
          3: begin
            sadr <= 3;
          end  // op=OUT4
          4: ;
          5: ;  // op=HIZ
          6: begin
            sadr <= 7;
          end  // op=OUTB
          7: begin
            wpc[0] <= wpc[1];
          end  // op=RET
          8: begin
            wpc[0] <= pc + 2;
            wpc[1] <= wpc[0];
          end  // op=CALL
          9: begin  // op=BX
            case (inst_high)
              0: begin
                if (!cond_op_be && !connected[port] && FULL_SPEED)
                  full_speed[port] <= dpi[0];
              end  // op=BE
              default: ;
            endcase
          end
          10: sadr <= 7;  // op=OUTR
          11: begin
            if (wk[port] > 0)
              wk[port] <= wk[port] - 1;
          end  // op=DEC
          12: ;  // op=SAVE
          13: ;  // op=IN
          14: ;  // op=WAIT
          15: ;  // op=LOAD
          default: ;
        endcase
      end
      S_SYNC: begin
        if (timing_0)
          ukprdy <= 1'b0;
      end
      S_WAIT: begin
        // Start each port slot at a fixed bit phase, even after a speed change.
        timing <= 0;
        prescaler <= 0;
      end
      S_LDI0: begin
        if (insth[3:0] == 4) begin
          if (insth[7:4] == 0) wk[port] <= hub_probe_read;
          if (insth == 8'h64 && hub_bit_slow != rom_dout[0]) begin
            timing <= 0; prescaler <= 0;
            hub_ls_first_bit <= rom_dout[0];
          end
        end else case(insth[5:4])
          2'b00 : wk[port] <= {inst_high,inst};            // LDI
          2'b01 : begin                                    // LDSTATE
            connected[port] <= inst[0];
            conct[port]     <= 0;
          end
          2'b10 : wk[port] <= wk[port] - {inst_high,inst}; // SUB
          2'b11 : begin
`ifdef YOSYS
            typ[port*3+2:port*3] <= inst[2:0]; // SETTYPE
`else // For diamond compatibility - will need adjusting for more than 2 ports.
            if(port[0])
              typ[5:3] <= inst[2:0];
            else
              typ[2:0] <= inst[2:0];
`endif
          end
          default : ;
        endcase
      end
      S_HIZ: begin
        if (timing_0) begin
          ug[port] <= 0;
        end
      end
      S_RX0: begin
        bitaddr <= 0;
        long_report <= wk[port] == 8'd129 || insth==8'h85;
        status_data1 <= 1'b0;
        long_remaining <= 10'd527;
        nak     <= 0;
        stall   <= 1;
        eot     <= 0;
        nrzrxct <= 0;
        timing  <= 0;
        ukprdy  <= 1'b0;
        dis     <= 1;
      end
      S_RX1: begin
        if (timing_rx) begin
          if (data01) begin
            if (!long_report) wk[port] <= wk[port] - 1 + 16;  // increase by size of CRC16
            ukprdy <= 1'b1;            // mark valid packet bytes
          end else if (payload && long_report && long_remaining != 0)
            long_remaining <= long_remaining - 1'b1;
          else if (payload && !long_report && wk[port] > 0)
            wk[port] <= wk[port] - 1;
          else if (eot) begin
            ukprdy <= 1'b0;
            delay  <= 1;
          end
        end
      end
      S_TX0: begin
        // At the FIRST LS SYNC byte after the FS PRE, launch the
        // first bit on the very next S_TX2 cycle. Do not wait for a
        // second free-running 40-clock bit cell after the speed switch.
        // Subsequent bytes retain the existing continuous bit timing.
        if (hub_ls_first_bit) begin
          timing <= 0; prescaler <= 0;
          hub_ls_first_bit <= 0;
        end
        if (insth[3:0] == 10) begin
          case ({inst_high,inst})
            0: sb <= tx_value;
            1: sb <= poll_token[7:0];
            2: sb <= {token_crc5(tx_value[3:0]), poll_token[10:8]};
            3: sb <= protocol_crc[7:0];
            4: sb <= protocol_crc[15:8];
            5: sb <= hub_frame[7:0];
            6: sb <= {hub_frame_crc5(hub_frame),hub_frame[10:8]};
            7: sb <= {5'b0,hub_port_sel};
            8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23: sb <= hub_port_crc;
            24:sb<=hid_token[7:0];
            25:sb<={hub_frame_crc5(hid_token),hid_token[10:8]};
            26:sb<=hid_config;
            27:sb<=hid_cfg_crc[7:0];
            28:sb<=hid_cfg_crc[15:8];
            default: sb <= 8'b0;
          endcase
        end else begin
          sb <= {inst_high, inst};
        end
      end
      S_TX2: begin
        delay <= 1;
      end
      S_SAVE0: begin
        addra <= inst[2:0];
      end
      S_SAVE1: begin
        addrb <= inst[2:0];
        save <= 1'b1;
      end
      S_LOAD0: begin
        addra <= inst[2:0];
        load <= 1'b1;
      end
      S_LOAD1: ;
      S_LOAD2: begin
        wk[port] <= load_data;
        sb <= load_data;
      end
      default: ;
    endcase

    // Sampling
    if (sample) begin
      ug[port] <= 0;
      dis <= di;
      eot <= eop || (long_report ? long_remaining == 0 : wk[port] == 0);  // eop or packet length
      if (bitaddr == 16) begin
        status_data1 <= data == 8'h4b;
        nak   <= data[3:0] == 4'b1010;
        stall <= data[3:0] == 4'b1110;
      end
      // Expect DATA1 with no payload. EOP is filtered separately from
      // the NRZI stream; allow one sample on either side of the bit count.
      if (status_rx && eop)
        stall <= !(ukprdy && status_data1 && bitaddr >= 10'd31 && bitaddr <= 10'd33);
      if (nrzrxct != 6 && !(&bitaddr)) begin  // ensure bitaddr won't overflow
        data[6:0] <= data[7:1];
        data[7]   <= dis == di;  // testing bit equality
        bitaddr   <= bitaddr + 1;
      end
      if (dis == di)
        nrzrxct <= nrzrxct + 1;
      else
        nrzrxct <= 0;
      // A stuffed bit holds bitaddr; defer the byte strobe to the next data bit.
      if (ukprdy && nrzrxct != 6 && bitaddr[2:0] == 3'b000) begin
        ukpdat <= data;
        if (long_report ? bitaddr <= 10'd80 : wk[port] >= 15)
          ukpstb <= 1'b1;
      end
    end

    // Transmission
    if (transmission) begin
      ug[port] <= 1;
      // A stuffed bit is sent before the pending bit or the EOP.
      if (tx_stuff) begin
        up[port] <= ~up[port];
        um[port] <= up[port];
        nrztxct <= 0;
      end else if (insth[3:0] == 6 || insth[3:0] == 10) begin
        up[port] <= dbit ? up[port] : ~up[port];
        um[port] <= dbit ? ~up[port] : up[port];
        if (!ug[port] || !dbit)
          nrztxct <= 0;
        else
          nrztxct <= nrztxct + 1;
      end else begin  // op=OUT4
        up[port] <= sb[{sadr[2] | ~polarity, sadr[1:0]}];
        um[port] <= sb[{sadr[2] |  polarity, sadr[1:0]}];
        nrztxct <= 0;
      end
      if (!tx_stuff && sadr > 0)
        sadr <= sadr - 1;
    end
  end

  for(tp=0;tp<PORTS;tp = tp + 1) begin : timeoutloop
    if (reset | (&conct[tp])) begin
      conct[tp] <= 0;
      connected[tp] <= 0;
      full_speed[tp] <= FULL_SPEED;
      // Release the lane on host reset or watchdog expiry. Firmware
      // asserts a USB bus reset explicitly with OUT4.
      ug[tp] <= 1'b0;
      up[tp] <= FULL_SPEED;
      um[tp] <= !FULL_SPEED;
    end
  end
end

endmodule
`default_nettype wire
// vim:ts=2 sw=2 tw=120 et
