module primer25k_hdmi_audio (
    input wire clk, audio_reset_n,
    input wire clk_pixel, clk_pixel_x5, video_reset_n,
    // CVFORGE_Volume_Longpress_v1
    input wire signed [13:0] pcm,
    input wire [1:0] volume_buttons,
    input wire volume_game_active,
    output wire [1:0] volume_keypad,
    input wire [11:0] amidar_trace,
    input wire amidar_trace_enable,
    output wire boot_logo_done,
    input wire sound_enabled,
    input wire [23:0] pixel_bgr, menu_grid_bgr,
    input wire menu, epx_requested, f18a_setting,
    input wire [7:0] sgm_flags,
    input wire [2:0] message, selection,
    input wire [3:0] count,
    input wire [703:0] rom_names,
    input wire [63:0] long_lengths,
    input wire name_write,
    input wire [10:0] name_address,
    input wire [7:0] name_data,
    output wire pixel_advance, frame_start,
    output wire [2:0] tmds_clk_p, tmds_clk_n,
    output wire [8:0] tmds_data_p, tmds_data_n
);
    // CVFORGE_Volume_Lite_v2
    // Identical 48 kHz sample pulses, compact modulo-three schedule.
    reg [15:0] sample_word;
    reg sample_toggle;
    wire sample_tick;
    primer25k_audio_tick audio_tick (
        .clk(clk), .reset_n(audio_reset_n), .sample_tick(sample_tick)
    );
    // Convert the one-pixel frame pulse to a toggle before crossing to 50MHz.
    // 60Hz gesture timing only; no change to the emulator's VDP/NMI timing.
    reg volume_frame_toggle;
    (* async_reg = "true" *) reg [2:0] volume_frame_sync;
    always @(posedge clk_pixel or negedge video_reset_n) begin
        if(!video_reset_n) volume_frame_toggle <= 0;
        else if(frame_start) volume_frame_toggle <= !volume_frame_toggle;
    end
    always @(posedge clk or negedge audio_reset_n) begin
        if(!audio_reset_n) volume_frame_sync <= 0;
        else volume_frame_sync <= {volume_frame_sync[1:0],volume_frame_toggle};
    end
    wire volume_frame_tick = volume_frame_sync[2] ^ volume_frame_sync[1];
    wire [3:0] volume_level;
    wire signed [15:0] volume_pcm;
    primer25k_volume_control volume_control (
        .clk(clk), .reset_n(audio_reset_n), .frame_tick(volume_frame_tick),
        .game_active(volume_game_active), .shoulders(volume_buttons),
        .keypad(volume_keypad), .volume(volume_level)
    );
    primer25k_volume_gain volume_gain (
        .pcm(pcm), .volume(volume_level), .scaled(volume_pcm)
    );
    always @(posedge clk or negedge audio_reset_n) begin
        if (!audio_reset_n) begin
            sample_word <= 0;
            sample_toggle <= 0;
        end else if (sample_tick) begin
            sample_word <= volume_pcm;
            sample_toggle <= !sample_toggle;
        end
    end

    // A held PCM word crosses with a toggle. At least 1041 source-clock
    // edges separate updates, so the word is stable when copied.
    (* async_reg = "true" *) reg [2:0] sample_sync;
    reg sample_ack, sample_valid;
    reg [15:0] sample_pixel;
    always @(posedge clk_pixel or negedge video_reset_n) begin
        if (!video_reset_n) begin
            sample_sync <= 0;
            sample_ack <= 0;
            sample_valid <= 0;
            sample_pixel <= 0;
        end else begin
            sample_sync <= {sample_sync[1:0],sample_toggle};
            sample_valid <= sample_sync[2] != sample_ack;
            if (sample_sync[2] != sample_ack) begin
                sample_ack <= sample_sync[2];
                sample_pixel <= sample_word;
            end
        end
    end

    wire [10:0] x;
    wire [9:0] y;
    wire [29:0] tmds_words;
    assign pixel_advance = video_reset_n && x < 1280 && y < 720;
    assign frame_start = x == 0 && y == 0;

    wire [23:0] screen_rgb;
    primer25k_rom_menu #(.FONT_FILE("src/coleco_boot/rom_menu_epx_font.mi")) rom_menu (
        .boot_logo_done(boot_logo_done), .clk(clk_pixel), .reset_n(video_reset_n), .frame_start(frame_start),
        .x(x), .y(y), .menu(menu), .f18a_setting(f18a_setting), .sgm_flags(sgm_flags), .epx_requested(epx_requested), .sound_enabled(sound_enabled), .volume_level(volume_level), .message(message), .selected(selection),
        .count(count), .names(rom_names), .long_lengths(long_lengths), .rgb(screen_rgb),
        .name_write_clk(clk), .name_write(name_write), .name_address(name_address), .name_data(name_data),
        .menu_grid_rgb({menu_grid_bgr[7:0],menu_grid_bgr[15:8],menu_grid_bgr[23:16]}),
        .game_rgb({pixel_bgr[7:0],pixel_bgr[15:8],pixel_bgr[23:16]})
    );

    (* async_reg = "true" *) reg [12:0] amidar_trace_meta, amidar_trace_video;
    always @(posedge clk_pixel or negedge video_reset_n) begin
        if (!video_reset_n) begin
            amidar_trace_meta <= 0;
            amidar_trace_video <= 0;
        end else begin
            amidar_trace_meta <= {amidar_trace_enable, amidar_trace};
            amidar_trace_video <= amidar_trace_meta;
        end
    end
    wire [3:0] amidar_box = x[9:6] - 4'd4;
    wire amidar_overlay = amidar_trace_video[12] && y >= 680 && y < 704 &&
                         x >= 256 && x < 1024 && x[5:0] >= 6'd8 && x[5:0] < 6'd56;
    wire [23:0] amidar_box_color = amidar_trace_video[amidar_box] ? 24'h28ff48 : 24'h802020;
    hdmi #(.VIDEO_ID_CODE(4),
           .AUDIO_RATE(48000), .AUDIO_BIT_WIDTH(16)) encoder (
        .clk_pixel_x5(clk_pixel_x5), .clk_pixel(clk_pixel),
        .audio_sample_valid(sample_valid), .reset(!video_reset_n),
        .rgb(screen_rgb),
        .audio_sample_word({sample_pixel,sample_pixel}),
        .tmds_parallel(tmds_words), .cx(x), .cy(y),
        .frame_width(), .frame_height(), .screen_width(), .screen_height()
    );

    genvar port, lane;
    generate for (port=0;port<3;port=port+1) begin : hdmi_port
        wire [2:0] serial_data;
        for (lane=0;lane<3;lane=lane+1) begin : hdmi_lane
            wire [9:0] word = tmds_words[lane*10 +: 10];
            OSER10 serializer_gowin (
                .Q(serial_data[lane]), .D0(word[0]), .D1(word[1]),
                .D2(word[2]), .D3(word[3]), .D4(word[4]), .D5(word[5]),
                .D6(word[6]), .D7(word[7]), .D8(word[8]), .D9(word[9]),
                .PCLK(clk_pixel), .FCLK(clk_pixel_x5), .RESET(!video_reset_n)
            );
        end
        ELVDS_OBUF output_driver [3:0] (
            .I({clk_pixel,serial_data}),
            .O({tmds_clk_p[port],tmds_data_p[port*3 +: 3]}),
            .OB({tmds_clk_n[port],tmds_data_n[port*3 +: 3]})
        );
    end endgenerate
endmodule

// Exact old 48 kHz sample cadence, expressed as 1042/1042/1041 clocks.
// Old phase recurrence: +48000 until >=49952000, then subtract 49952000.
// Dividing by 16000 gives phase 0->1->2->0 after successive sample ticks.
// The three reload intervals below preserve the tick on EVERY clock.
module primer25k_audio_tick (
    input wire clk, reset_n,
    output wire sample_tick
);
    reg [10:0] countdown;
    reg [1:0] thirds;
    assign sample_tick = countdown==0;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            countdown <= 11'd1041;
            thirds <= 0;
        end else if(sample_tick) begin
            countdown <= thirds==2'd1 ? 11'd1040 : 11'd1041;
            thirds <= thirds==2'd2 ? 2'd0 : thirds+1'b1;
        end else countdown <= countdown-1'b1;
    end
endmodule

// Volume gesture timing uses the existing 60 Hz video frame event.
// A single six-bit downcounter and a single terminal-count comparator.
module primer25k_volume_control #(
    parameter [5:0] HOLD_TICKS = 6'd36,   // ~600 ms
    parameter [5:0] REPEAT_TICKS = 6'd12, // ~200 ms
    parameter [5:0] KEY_TICKS = 6'd5      // ~83 ms
) (
    input wire clk, reset_n, frame_tick, game_active,
    input wire [1:0] shoulders,
    output wire [1:0] keypad,
    output reg [3:0] volume
);
    localparam WAIT_RELEASE=3'd0, IDLE=3'd1, HOLD=3'd2,
               REPEAT_VOLUME=3'd3, KEY_PULSE=3'd4;
    reg [2:0] state;
    reg owner_r;
    reg [5:0] timer;
    wire [1:0] owner = {owner_r,!owner_r};
    wire single_press = shoulders[0] ^ shoulders[1];
    wire expired = frame_tick && timer==0;
    wire step = game_active && expired && shoulders==owner &&
                (state==HOLD || state==REPEAT_VOLUME);

    assign keypad = game_active && state==KEY_PULSE ? owner : 2'b00;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) volume <= 4'd6;
        else if(step) begin
            if(owner_r && volume!=8) volume <= volume+1'b1;
            else if(!owner_r && volume!=0) volume <= volume-1'b1;
        end
    end

    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin
            state<=WAIT_RELEASE; owner_r<=0; timer<=0;
        end else if(!game_active) begin
            state<=WAIT_RELEASE; timer<=0;
        end else begin
            // Default decrement is shared by all three timed states.
            if(frame_tick && timer!=0) timer<=timer-1'b1;
            case(state)
                WAIT_RELEASE: if(shoulders==0) state<=IDLE;
                IDLE: begin
                    if(single_press) begin
                        owner_r<=shoulders[1]; timer<=HOLD_TICKS-1'b1; state<=HOLD;
                    end else if(shoulders!=0) state<=WAIT_RELEASE;
                end
                HOLD: begin
                    if(shoulders==0) begin
                        timer<=KEY_TICKS-1'b1; state<=KEY_PULSE;
                    end else if(shoulders!=owner) state<=WAIT_RELEASE;
                    else if(expired) begin
                        timer<=REPEAT_TICKS-1'b1; state<=REPEAT_VOLUME;
                    end
                end
                REPEAT_VOLUME: begin
                    if(shoulders==0) state<=IDLE;
                    else if(shoulders!=owner) state<=WAIT_RELEASE;
                    else if(expired) timer<=REPEAT_TICKS-1'b1;
                end
                KEY_PULSE: begin
                    if(single_press) begin
                        owner_r<=shoulders[1]; timer<=HOLD_TICKS-1'b1; state<=HOLD;
                    end else if(shoulders!=0) state<=WAIT_RELEASE;
                    else if(expired) state<=IDLE;
                end
                default: state<=WAIT_RELEASE;
            endcase
        end
    end
endmodule

// Same signed output as the old binary shift/add gain, but request a
// dedicated Gowin DSP multiplier rather than two fabric adders and masks.
module primer25k_volume_gain (
    input wire signed [13:0] pcm,
    input wire [3:0] volume,
    output wire signed [15:0] scaled
);
    wire signed [18:0] product /* synthesis syn_dspstyle = "dsp" */;
    assign product = pcm * $signed({1'b0,volume});
    assign scaled = product[16:1]; // divide by two, arithmetic floor
endmodule

// Identical eight ascending strips at the same pixels as the first version.
// Compare only three-bit row/column bands, not full-width distances.
module primer25k_volume_bars (
    input wire [10:0] x,
    input wire [9:0] y,
    input wire [3:0] volume,
    input wire sound_enabled, game_visible,
    output wire show_bar, lit_bar
);
    wire [2:0] segment = x[6:4] + 3'd1;
    wire [2:0] row_from_bottom = 3'd5-y[4:2];
    assign show_bar = game_visible && x[10:4]>=7'd71 && x[10:4]<7'd79 &&
        y[9:2]>=8'd22 && y[9:2]<8'd30 &&
        x[3:0]>=4'd3 && x[3:0]<4'd13 && row_from_bottom<=segment;
    assign lit_bar = show_bar && sound_enabled && {1'b0,segment}<volume;
endmodule
