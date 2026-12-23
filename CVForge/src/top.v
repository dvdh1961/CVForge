module top(
  input clk,
  input resetn,
  inout usb_dp,
  inout usb_dm,











  output       tmds_clk_n_2,
  output       tmds_clk_p_2,
  output [2:0] tmds_d_n_2,
  output [2:0] tmds_d_p_2,
  output sd_clk, sd_cmd, sd_dat1, sd_dat2, sd_dat3,
  input sd_dat0,
  inout [15:0] IO_sdram_dq,
  output [12:0] O_sdram_addr,
  output [1:0] O_sdram_ba, O_sdram_dqm,
  output O_sdram_clk, O_sdram_cs_n, O_sdram_ras_n, O_sdram_cas_n, O_sdram_wen_n
);
wire tmds_clk_n_0;
wire tmds_clk_p_0;
wire [2:0] tmds_d_n_0;
wire [2:0] tmds_d_p_0;
wire tmds_clk_n_1;
wire tmds_clk_p_1;
wire [2:0] tmds_d_n_1;
wire [2:0] tmds_d_p_1;


wire pll_lock, clk_p5, clk_p, sys_resetn;

Gowin_PLL Gowin_PLL_inst(
    .lock(pll_lock), //output lock
    .clkout0(clk_p5), //output clkout0
    .clkin(clk) //input clkin
);

 Gowin_CLKDIV Gowin_CLKDIV_inst(
     .clkout(clk_p), //output clkout
     .hclkin(clk_p5), //input hclkin
     .resetn(pll_lock) //input resetn
 );

//div_5clk div_5clk_inst(
//.clk(clk_p5),
//.rst_n(pll_lock),
//.clk_out(clk_p)
//);

Reset_Sync u_Reset_Sync (
  .resetn(sys_resetn),
  .ext_reset(~resetn & pll_lock),
  .clk(clk_p)
);
 
wire z80_reset_n;
wire pixel_reset_n, pixel_advance, frame_start, show_tiles;
wire [23:0] tile_pixel;
wire vdp_enable, vdp_read_n, vdp_write_n, vdp_control_port;
wire vdp_idle, vdp_sample;
wire [7:0] vdp_tx, vdp_rx, source_x, source_y;
wire [7:0] source_color;
wire f18a_clk, f18a_video_clk, f18a_lock, f18a_done, f18a_irq_n;
wire f18a_setting, f18a_game;
wire signed [13:0] psg_pcm /* synthesis syn_keep = 1 */;
Reset_Sync z80_reset (
    .clk(clk),
    .ext_reset(~resetn & pll_lock),
    .resetn(z80_reset_n)
);
// Old video cadence: 170 MHz / (2576 * 1120).
// In the 50 MHz CPU domain that is 17 events per 14,425,600 clocks.
wire [11:0] pad;
wire [11:0] pad2;
// CVFORGE_Volume_Longpress_v1
wire menu_page_l2;
wire [1:0] volume_keypad;
wire [3:0] usb_status;
wire [2:0] usb_stage;

primer25k_sn30 #(.USB_ROM("C:/Users/danny/Documents/QT_projects/GoxinProgrammer/test/CVForge/src/sn30_usb/usb_hid_host_rom_hub_probe.mem")) sn30 (
    .page_l2(menu_page_l2), .clk(clk), .reset_n(z80_reset_n),
    .usb_dp(usb_dp), .usb_dm(usb_dm), .pad(pad), .pad2(pad2), .usb_status(usb_status), .usb_stage(usb_stage)
);
wire [31:0] sd_lba;
wire sd_request, sd_ready, sd_byte_valid, sd_done, sd_error;
wire [8:0] sd_byte_address;
wire [7:0] sd_byte_data, sd_rom_data;
wire [19:0] sd_rom_address;
wire [20:0] sd_rom_size;
wire [7:0] sd_sgm_flags;
wire boxxle_mode;
wire ocm_mode, sgm_probe_allowed, sgm_probe, sgm_enabled;
wire sgm_mode, mem_initialized, loader_idle, loader_error;
wire mem_request, mem_write, mem_ready, mem_done;
wire catalog_hold, catalog_request, catalog_write, catalog_ready, catalog_done;
wire cart_mem_ready, cart_mem_done;
wire [20:0] catalog_address;
wire [7:0] catalog_data;
reg catalog_owns_response;
always @(posedge clk or negedge z80_reset_n)
    if (!z80_reset_n) catalog_owns_response <= 1'b0;
    else if (mem_ready && (catalog_request || mem_request))
        catalog_owns_response <= catalog_request;
assign catalog_ready = mem_ready;
assign cart_mem_ready = mem_ready && !catalog_request;
assign catalog_done = mem_done && catalog_owns_response;
assign cart_mem_done = mem_done && !catalog_owns_response;

wire [20:0] mem_address;
wire [7:0] mem_data, mem_result;
wire ext_selected, ext_wait_n;
wire [7:0] ext_result, z80_out;
wire [15:0] z80_addr;
wire z80_mreq_n, z80_iorq_n, z80_rd_n, z80_wr_n;
wire [7:0] sgm_port = z80_addr[7:0];
assign sgm_probe = sd_game_ready && !sd_menu && z80_mreq_n && !z80_iorq_n &&
    ((!z80_wr_n && (sgm_port==8'h50 || sgm_port==8'h51 || sgm_port==8'h53)) ||
     (!z80_rd_n && sgm_port==8'h52));
assign sgm_enabled = sgm_mode || (sgm_probe_allowed && sgm_probe);
wire sd_rom_write, sd_game_ready, sd_menu;
wire [2:0] sd_selection, sd_message;
wire [3:0] sd_count;
wire [703:0] sd_names;
wire [63:0] sd_long_lengths;
wire sd_name_write;
wire [10:0] sd_name_address;
wire [7:0] sd_name_data;
assign sd_dat1 = 1'b1;
assign sd_dat2 = 1'b1;
primer25k_sd_sector sd_card (
    .catalog_hold(catalog_hold),
    .clk(clk), .reset_n(z80_reset_n), .sd_dat0(sd_dat0),
    .sd_clk(sd_clk), .sd_cmd(sd_cmd), .sd_dat3(sd_dat3),
    .request(sd_request), .lba(sd_lba), .ready(sd_ready),
    .byte_valid(sd_byte_valid), .byte_address(sd_byte_address),
    .byte_data(sd_byte_data), .sector_done(sd_done), .failed(sd_error)
);
wire boot_logo_done;
(* async_reg = "true" *) reg [1:0] boot_logo_sync;
reg boot_menu_input;
always @(posedge clk or negedge z80_reset_n) begin
    if (!z80_reset_n) begin
        boot_logo_sync <= 0;
        boot_menu_input <= 0;
    end else begin
        boot_logo_sync <= {boot_logo_sync[0], boot_logo_done};
        if (boot_logo_sync[1] && pad == 0)
            boot_menu_input <= 1'b1;
    end
end
primer25k_fat32 rom_loader (
    .catalog_hold(catalog_hold), .catalog_request(catalog_request),
    .catalog_write(catalog_write), .catalog_address(catalog_address), .catalog_data(catalog_data),
    .catalog_ready(catalog_ready), .catalog_done(catalog_done), .catalog_result(mem_result),
    .page_l2(menu_page_l2), .clk(clk), .reset_n(z80_reset_n), .pad(boot_menu_input ? (pad) : 12'b0),
    .request(sd_request), .lba(sd_lba), .ready(sd_ready && mem_initialized),
    .byte_valid(sd_byte_valid), .byte_address(sd_byte_address),
    .byte_data(sd_byte_data), .sector_done(sd_done), .failed(sd_error || loader_error),
    .rom_write(sd_rom_write), .rom_address(sd_rom_address),
    .rom_data(sd_rom_data), .rom_size(sd_rom_size), .game_ready(sd_game_ready),
    .menu(sd_menu), .selected(sd_selection), .count(sd_count),
    .names(sd_names), .message(sd_message),
    .long_lengths(sd_long_lengths), .name_write(sd_name_write),
    .sgm_mode(sgm_mode), .ocm_mode(ocm_mode), .boxxle_mode(boxxle_mode),
    .f18a_setting(f18a_setting), .f18a_game(f18a_game), .sgm_probe_allowed(sgm_probe_allowed), .sgm_probe(sgm_probe), .sgm_flags(sd_sgm_flags), .storage_idle(loader_idle),
    .name_address(sd_name_address), .name_data(sd_name_data)
);
wire [3:0] amidar_ay_trace;
reg [5:0] amidar_seen;
wire amidar_mem_read = !z80_mreq_n && !z80_rd_n;
wire amidar_io_write = !z80_iorq_n && !z80_wr_n;
wire amidar_io_read = !z80_iorq_n && !z80_rd_n;
always @(posedge clk or negedge z80_reset_n) begin
    if (!z80_reset_n)
        amidar_seen <= 0;
    else if (!sd_game_ready)
        amidar_seen <= 0;
    else begin
        if (amidar_mem_read && z80_addr[15]) amidar_seen[0] <= 1'b1;
        if (!z80_mreq_n && !z80_wr_n && z80_addr[15] &&
            z80_addr[12:2] == 11'h7ff) amidar_seen[1] <= 1'b1;
        if (amidar_io_write && z80_addr[7:0] == 8'h51) amidar_seen[2] <= 1'b1;
        if (amidar_io_write && z80_addr[7:0] == 8'hbe) amidar_seen[3] <= 1'b1;
        if (amidar_io_read && z80_addr[7:0] == 8'hbf) amidar_seen[4] <= 1'b1;
        if (!f18a_irq_n) amidar_seen[5] <= 1'b1;
    end
end
wire [11:0] amidar_trace = {amidar_seen[5:3], amidar_ay_trace,
                            amidar_seen[2:0], sgm_mode, ocm_mode};
primer25k_mister_z80 cartridge_boot (
    .opcode_keypad(1'b1),
    .amidar_ay_trace(amidar_ay_trace),
    .clk(clk), .reset_n(z80_reset_n && sd_game_ready && f18a_lock), .f18a_done(f18a_done), .f18a_irq_n(f18a_irq_n), .pad(sd_menu ? 12'b0 : {volume_keypad,pad[9:0]}), .pad2(sd_menu ? 12'b0 : pad2),
    .vdp_enable(vdp_enable), .vdp_read_n(vdp_read_n), .vdp_write_n(vdp_write_n),
    .vdp_control_port(vdp_control_port), .vdp_data_out(vdp_tx), .vdp_data_in(vdp_rx),
    .vdp_idle(vdp_idle), .audio_pcm(psg_pcm), .sgm_mode(sgm_enabled),
    .ext_selected(ext_selected), .ext_wait_n(ext_wait_n), .ext_result(ext_result),
    .z80_addr(z80_addr), .z80_out(z80_out), .z80_mreq_n(z80_mreq_n),
    .z80_iorq_n(z80_iorq_n), .z80_rd_n(z80_rd_n), .z80_wr_n(z80_wr_n)
);
primer25k_cart_bus cart_bus (
    .clk(clk), .reset_n(z80_reset_n), .game_reset_n(z80_reset_n && sd_game_ready),
    .rom_write(sd_rom_write), .rom_address(sd_rom_address), .rom_data(sd_rom_data),
    .rom_size(sd_rom_size), .sgm_mode(sgm_enabled), .ocm_mode(ocm_mode), .boxxle_mode(boxxle_mode), .cpu_address(z80_addr), .cpu_out(z80_out),
    .mreq_n(z80_mreq_n), .iorq_n(z80_iorq_n), .rd_n(z80_rd_n), .wr_n(z80_wr_n),
    .selected(ext_selected), .wait_n(ext_wait_n), .read_data(ext_result),
    .mem_request(mem_request), .mem_write(mem_write), .mem_address(mem_address),
    .mem_data(mem_data), .mem_ready(cart_mem_ready), .mem_done(cart_mem_done), .mem_result(mem_result),
    .loader_idle(loader_idle), .loader_error(loader_error)
);
primer25k_sdram cart_storage (
    .clk(clk), .reset_n(z80_reset_n), .request(catalog_request || mem_request), .write(catalog_request ? catalog_write : mem_write),
    .address(catalog_request ? catalog_address : mem_address),
    .data_in(catalog_request ? catalog_data : mem_data), .ready(mem_ready),
    .initialized(mem_initialized), .done(mem_done), .data_out(mem_result),
    .dq(IO_sdram_dq), .addr(O_sdram_addr), .ba(O_sdram_ba), .dqm(O_sdram_dqm),
    .mem_clk(O_sdram_clk), .cs_n(O_sdram_cs_n), .ras_n(O_sdram_ras_n),
    .cas_n(O_sdram_cas_n), .we_n(O_sdram_wen_n)
);
primer25k_f18a_pll f18a_clocks (
    .clk(clk), .lock(f18a_lock), .core_clk(f18a_clk), .video_clk(f18a_video_clk)
);
primer25k_f18a_host f18a_video (
    .clk(clk), .core_clk(f18a_clk), .video_clk(f18a_video_clk), .enhanced(f18a_game),
    .reset_n(z80_reset_n && sd_game_ready && f18a_lock),
    .read_n(vdp_read_n), .write_n(vdp_write_n), .control(vdp_control_port),
    .data_out(vdp_tx), .data_in(vdp_rx), .bus_done(f18a_done),
    .bus_idle(vdp_idle), .irq_n(f18a_irq_n),
    .sample_pixel(vdp_sample), .source_x(source_x), .source_y(source_y),
    .source_color(source_color)
);
reg sound_enabled, sound_combo_held;
wire sound_combo = pad[9] && pad[2];
always @(posedge clk or negedge z80_reset_n) begin
    if (!z80_reset_n) begin
        sound_enabled <= 1'b1;
        sound_combo_held <= 1'b0;
    end else begin
        sound_combo_held <= sound_combo;
        if ((sd_menu || sd_game_ready) && sound_combo && !sound_combo_held)
            sound_enabled <= !sound_enabled;
    end
end
reg epx_requested, epx_combo_held;
wire epx_combo = pad[8] && pad[2];
always @(posedge clk or negedge z80_reset_n) begin
    if (!z80_reset_n) begin
        epx_requested <= 1'b1;
        epx_combo_held <= 1'b0;
    end else begin
        epx_combo_held <= epx_combo;
        if ((sd_menu || sd_game_ready) && epx_combo && !epx_combo_held)
            epx_requested <= !epx_requested;
    end
end
wire [23:0] menu_grid_bgr;
primer25k_mister_frames color_video (
    .epx_requested(epx_requested),
    .source_clk(f18a_video_clk), .source_reset_n(z80_reset_n && sd_game_ready && f18a_lock), .source_sample(vdp_sample),
    .source_x(source_x), .source_y(source_y), .source_color(source_color),
    .pixel_clk(clk_p), .pixel_reset_n(pixel_reset_n),
    .pixel_advance(pixel_advance), .frame_start(frame_start),
    .show_tiles(show_tiles), .pixel_color(tile_pixel), .menu_grid_bgr(menu_grid_bgr)
);

assign pixel_reset_n = sys_resetn;
primer25k_hdmi_audio hdmi_audio (
    .volume_buttons(pad[11:10]), .volume_keypad(volume_keypad),
    .volume_game_active(sd_game_ready && !sd_menu && f18a_lock),
    .menu_grid_bgr(menu_grid_bgr),
    .amidar_trace(amidar_trace), .amidar_trace_enable(sd_game_ready),
    .boot_logo_done(boot_logo_done),
    .clk(clk), .audio_reset_n(z80_reset_n),
    .clk_pixel(clk_p), .clk_pixel_x5(clk_p5), .video_reset_n(pixel_reset_n),
    .pcm((sd_menu || !sound_enabled) ? 14'b0 : psg_pcm),
    .sound_enabled(sound_enabled),
    .menu(sd_menu), .f18a_setting(f18a_setting), .sgm_flags(sd_sgm_flags), .epx_requested(epx_requested), .message(sd_message), .selection(sd_selection),
    .count(sd_count), .rom_names(sd_names), .long_lengths(sd_long_lengths),
    .name_write(sd_name_write), .name_address(sd_name_address), .name_data(sd_name_data), .pixel_bgr(show_tiles ? tile_pixel : 24'b0),
    .pixel_advance(pixel_advance), .frame_start(frame_start),
    .tmds_clk_p({tmds_clk_p_2,tmds_clk_p_1,tmds_clk_p_0}),
    .tmds_clk_n({tmds_clk_n_2,tmds_clk_n_1,tmds_clk_n_0}),
    .tmds_data_p({tmds_d_p_2,tmds_d_p_1,tmds_d_p_0}),
    .tmds_data_n({tmds_d_n_2,tmds_d_n_1,tmds_d_n_0})
);

 







endmodule

module Reset_Sync (
 input clk,
 input ext_reset,
 output resetn
);

 reg [3:0] reset_cnt = 0;
 
 always @(posedge clk or negedge ext_reset) begin
     if (~ext_reset)
         reset_cnt <= 4'b0;
     else
         reset_cnt <= reset_cnt + !resetn;
 end
 
 assign resetn = &reset_cnt;

endmodule

module div_5clk(
input clk,
input rst_n,
output clk_out
);

reg [3:0] cnt;
reg clk_p;
reg clk_n;

always@(posedge clk or negedge rst_n)begin
    if(!rst_n)begin
        cnt<=1'b0;
    end
    else if(cnt==3'b100)begin
        cnt<='b0;
    end
    else
        cnt<=cnt+1'b1;
end    

always@(posedge clk or negedge rst_n)begin
    if(!rst_n)begin
        clk_p<='b0;
    end
    else if(cnt<=1'b1)begin
        clk_p<=1'b1;
    end
    else begin
        clk_p<=1'b0;
    end
end

always@(negedge clk )begin//注意这里是低电平有效，而不是打一拍（延迟一个时钟周期），所以只延迟半个时钟周期
    clk_n <= clk_p;
end

assign  clk_out = clk_p | clk_n;
    
endmodule