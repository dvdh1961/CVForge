module primer25k_mister_frames (
    input wire source_clk, source_reset_n,
    input wire source_sample,
    input wire [7:0] source_x, source_y,
    input wire [7:0] source_color,
    input wire pixel_clk, pixel_reset_n, pixel_advance, frame_start,
    input wire epx_requested,
    output wire show_tiles,
    output wire [23:0] pixel_color, menu_grid_bgr
);
    // One dual-clock 256x192 RGB332 buffer keeps BSRAM use within range.
    reg published;
    always @(posedge source_clk or negedge source_reset_n)
        if (!source_reset_n) published <= 0;
        else if (source_sample && source_x==255 && source_y==191) published <= 1;
    wire frame_end;
    (* async_reg = "true" *) reg pub_sync1, pub_sync2;
    reg frame_valid;
    always @(posedge pixel_clk or negedge pixel_reset_n) begin
        if (!pixel_reset_n) begin
            pub_sync1 <= 0;
            pub_sync2 <= 0;
            frame_valid <= 0;
        end else begin
            pub_sync1 <= published;
            pub_sync2 <= pub_sync1;
            if (frame_end)
                frame_valid <= pub_sync2;
        end
    end
    wire [15:0] write_address = {source_y,source_x};
    reg epx_sync1, epx_sync2, epx_enabled;
    always @(posedge pixel_clk or negedge pixel_reset_n) begin
        if (!pixel_reset_n) begin
            epx_sync1 <= 0;
            epx_sync2 <= 0;
            epx_enabled <= 0;
        end else begin
            epx_sync1 <= epx_requested;
            epx_sync2 <= epx_sync1;
            if (pixel_advance && frame_start)
                epx_enabled <= epx_sync2;
        end
    end

    reg [10:0] x, y;
    reg [7:0] tile_x, tile_y;
    reg [6:0] scale_x_phase, scale_y_phase;
    reg inside_output;
    wire [10:0] request_x = x + 11'd1;
    // Center 952x714 in the unchanged 1280x720 raster.
    wire game_vertical_714 = y >= 11'd3 && y < 11'd717;
    wire scale_next_row = game_vertical_714 && y < 11'd716;
    wire in_tiles = !frame_start && game_vertical_714 &&
                    request_x >= 11'd164 && request_x < 11'd1116;
    assign frame_end = pixel_advance && !frame_start && x == 1279 && y == 719;
    wire row_step = pixel_advance && !frame_start && x == 1279 &&
                    scale_next_row && scale_y_phase >= 7'd87;
    wire frame_fetch;
    wire [15:0] fetch_address;
    // With EPX off, visible pixels need the framebuffer read port.
    wire direct_read = !epx_enabled && pixel_advance && in_tiles;
    wire [15:0] read_address = (frame_fetch && !direct_read) ?
                               fetch_address : {tile_y,tile_x};
    wire frame_read = frame_fetch || (pixel_advance && in_tiles);
    reg fetch_right_half, fetch_lower_half;
    wire [7:0] epx_index, raw_index;
    primer25k_epx_lines lines (
        .clk(pixel_clk), .reset_n(pixel_reset_n),
        .preload(frame_end && pub_sync2),
        .next_row(row_step && frame_valid), .tile_y(tile_y),
        .display_x(tile_x), .display_read(pixel_advance && in_tiles),
        .right_half(fetch_right_half), .lower_half(fetch_lower_half),
        .frame_read(frame_fetch), .frame_address(fetch_address),
        .frame_index(raw_index), .pixel_index(epx_index)
    );

    always @(posedge pixel_clk) if (pixel_advance && in_tiles) begin
        fetch_right_half <= scale_x_phase >= 7'd60;
        fetch_lower_half <= scale_y_phase >= 7'd60;
    end
    reg [4:0] selected_ram;
    always @(posedge pixel_clk) if (frame_read)
        selected_ram <= read_address[15:11];

    always @(posedge pixel_clk or negedge pixel_reset_n) begin
        if (!pixel_reset_n) begin
            x <= 0;
            y <= 0;
            tile_x <= 0;
            tile_y <= 0;
            scale_x_phase <= 0;
            scale_y_phase <= 0;
            inside_output <= 0;
        end else if (pixel_advance) begin
            inside_output <= in_tiles;
            if (!in_tiles) begin
                tile_x <= 0;
                scale_x_phase <= 0;
            end else if (scale_x_phase >= 7'd87) begin
                tile_x <= tile_x + 1'b1;
                scale_x_phase <= scale_x_phase - 7'd87;
            end else
                scale_x_phase <= scale_x_phase + 7'd32;

            if (frame_start) begin
                x <= 1;
                y <= 0;
                tile_y <= 0;
                scale_y_phase <= 0;
            end else if (x == 11'd1279) begin
                x <= 0;
                if (y == 11'd719) begin
                    y <= 0;
                    tile_y <= 0;
                    scale_y_phase <= 0;
                end else begin
                    y <= y + 1'b1;
                    if (!scale_next_row) begin
                        tile_y <= 0;
                        scale_y_phase <= 0;
                    end else if (scale_y_phase >= 7'd87) begin
                        tile_y <= tile_y + 1'b1;
                        scale_y_phase <= scale_y_phase - 7'd87;
                    end else
                        scale_y_phase <= scale_y_phase + 7'd32;
                end
            end else
                x <= x + 1'b1;
        end
    end

    wire [191:0] ram_colors;
    genvar segment;
    generate for (segment=0; segment<24; segment=segment+1) begin : frame_segment
        localparam [4:0] SEGMENT = segment;
        wire [15:0] color_out;
        DPB ram (
            .DOA(), .DOB(color_out), .CLKA(source_clk), .CLKB(pixel_clk),
            .OCEA(1'b1), .OCEB(1'b1),
            .CEA(source_sample && write_address[15:11] == SEGMENT),
            .CEB(frame_read && read_address[15:11] == SEGMENT),
            .RESETA(1'b0), .RESETB(1'b0), .WREA(1'b1), .WREB(1'b0),
            .BLKSELA(3'b0), .BLKSELB(3'b0),
            .ADA({write_address[10:0],3'b000}), .ADB({read_address[10:0],3'b000}),
            .DIA({8'b0,source_color}), .DIB(16'b0)
        );
        defparam ram.READ_MODE0 = 1'b0;
        defparam ram.READ_MODE1 = 1'b0;
        defparam ram.WRITE_MODE0 = 2'b00;
        defparam ram.WRITE_MODE1 = 2'b00;
        defparam ram.BIT_WIDTH_0 = 8;
        defparam ram.BIT_WIDTH_1 = 8;
        defparam ram.BLK_SEL_0 = 3'b000;
        defparam ram.BLK_SEL_1 = 3'b000;
        defparam ram.RESET_MODE = "SYNC";
        assign ram_colors[segment*8 +: 8] = color_out[7:0];
    end endgenerate

    assign raw_index = ram_colors[{selected_ram,3'b000} +: 8];
    wire [7:0] game_pixel = epx_enabled ? epx_index : raw_index;
    assign show_tiles = frame_valid;
    // 32-pixel grid. Match the same pixel request as the game scaler.
    reg [7:0] bezel_frame;
    reg bezel_valid, bezel_vertical, bezel_horizontal;
    wire outer_game_field = !frame_start &&
                            request_x >= 11'd160 && request_x < 11'd1120;
    wire right_bezel = request_x >= 11'd1120;
    wire [4:0] bezel_x = frame_start ? 5'd0 : request_x[4:0];
    wire [4:0] bezel_y = frame_start ? 5'd0 : y[4:0];
    wire [4:0] bezel_x_phase = bezel_frame[5:1];
    wire [4:0] bezel_y_phase = bezel_frame[6:2];
    wire [4:0] grid_x = right_bezel ? bezel_x - bezel_x_phase : bezel_x + bezel_x_phase;
    wire [4:0] grid_y = right_bezel ? bezel_y - bezel_y_phase : bezel_y + bezel_y_phase;
    always @(posedge pixel_clk or negedge pixel_reset_n) begin
        if (!pixel_reset_n) begin
            bezel_frame <= 0;
            bezel_valid <= 0;
            bezel_vertical <= 0;
            bezel_horizontal <= 0;
        end else if (pixel_advance) begin
            // Advance during vertical blanking so the whole frame has one phase.
            if (frame_end)
                bezel_frame <= bezel_frame + 1'b1;
            bezel_valid <= !outer_game_field;
            bezel_vertical <= grid_x == 0;
            bezel_horizontal <= grid_y == 0;
        end
    end

    // Change the grid color only between visible frames.
    reg [3:0] fade_index;
    reg [6:0] fade_tick;
    reg [23:0] fade_color;
    wire [3:0] fade_next = fade_index == 4'd13 ? 4'd0 : fade_index + 1'b1;
    wire [23:0] fade_from = grid_palette(fade_index);
    wire [23:0] fade_to = grid_palette(fade_next);
    wire [5:0] fade_step = fade_tick[6:1];

    function [23:0] grid_palette;
        input [3:0] index;
        begin
            // BGR. Transparent has no display color, so use deep blue for that slot.
            case (index)
                4'd0:  grid_palette = 24'hda6019;
                4'd1:  grid_palette = 24'h21c842;
                4'd2:  grid_palette = 24'h5edc78;
                4'd3:  grid_palette = 24'h5455ed;
                4'd4:  grid_palette = 24'h7d76ff;
                4'd5:  grid_palette = 24'hd45452;
                4'd6:  grid_palette = 24'h20dff0;
                4'd7:  grid_palette = 24'hfc5454;
                4'd8:  grid_palette = 24'hff7978;
                4'd9:  grid_palette = 24'hd4c354;
                4'd10: grid_palette = 24'he6d080;
                4'd11: grid_palette = 24'h21b03b;
                4'd12: grid_palette = 24'hc95bba;
                4'd13: grid_palette = 24'hcccccc;
                default: grid_palette = 24'hda6019;
            endcase
        end
    endfunction

    function [7:0] mix_channel;
        input [7:0] from_channel, to_channel;
        input [5:0] step;
        reg [6:0] remaining;
        reg [14:0] blended;
        begin
            remaining = 7'd64 - {1'b0,step};
            blended = from_channel * remaining + to_channel * step;
            mix_channel = blended[13:6];
        end
    endfunction

    always @(posedge pixel_clk or negedge pixel_reset_n) begin
        if (!pixel_reset_n) begin
            fade_index <= 0;
            fade_tick <= 0;
            fade_color <= 24'hda6019;
        end else if (frame_end) begin
            fade_tick <= fade_tick + 1'b1;
            if (fade_tick == 7'd127)
                fade_index <= fade_next;
            fade_color <= {mix_channel(fade_from[23:16], fade_to[23:16], fade_step),
                           mix_channel(fade_from[15:8], fade_to[15:8], fade_step),
                           mix_channel(fade_from[7:0], fade_to[7:0], fade_step)};
        end
    end

    wire [23:0] medium_color = (fade_color >> 1) & 24'h7f7f7f;
    wire [23:0] faint_color = (fade_color >> 2) & 24'h3f3f3f;
    wire [23:0] background_color = (fade_color >> 4) & 24'h0f0f0f;
    wire [23:0] bezel_color = bezel_horizontal && bezel_vertical ? fade_color :
                              bezel_vertical ? medium_color :
                              bezel_horizontal ? faint_color : background_color;
    // One uninterrupted coordinate system across the whole menu.
    reg [4:0] menu_grid_phase_x, menu_grid_phase_y;
    reg [7:0] menu_grid_lfsr;
    reg [2:0] menu_grid_direction;
    reg [6:0] menu_grid_frames;
    reg menu_grid_v, menu_grid_h;
    wire [4:0] menu_grid_x = bezel_x - menu_grid_phase_x;
    wire [4:0] menu_grid_y = bezel_y - menu_grid_phase_y;
    wire [2:0] proposed_direction = menu_grid_lfsr[2:0];
    wire [7:0] lfsr_step = {menu_grid_lfsr[6:0],
        menu_grid_lfsr[7] ^ menu_grid_lfsr[5] ^ menu_grid_lfsr[4] ^ menu_grid_lfsr[3]};
    always @(posedge pixel_clk or negedge pixel_reset_n) begin
        if (!pixel_reset_n) begin
            menu_grid_phase_x <= 0;
            menu_grid_phase_y <= 0;
            menu_grid_lfsr <= 8'hb7;
            menu_grid_direction <= 0;
            menu_grid_frames <= 0;
            menu_grid_v <= 0;
            menu_grid_h <= 0;
        end else begin
            if (pixel_advance) begin
                menu_grid_v <= menu_grid_x == 0;
                menu_grid_h <= menu_grid_y == 0;
            end
            if (frame_end) begin
                menu_grid_frames <= menu_grid_frames + 1'b1;
                if (menu_grid_frames == 7'd119) begin
                    menu_grid_frames <= 0;
                    menu_grid_lfsr <= lfsr_step;
                    menu_grid_direction <= proposed_direction == menu_grid_direction ?
                                           proposed_direction + 3'd1 : proposed_direction;
                end
                if (!menu_grid_frames[0]) begin
                    case (menu_grid_direction)
                        0,1,7: menu_grid_phase_x <= menu_grid_phase_x + 5'd1;
                        3,4,5: menu_grid_phase_x <= menu_grid_phase_x - 5'd1;
                        default: ;
                    endcase
                    case (menu_grid_direction)
                        1,2,3: menu_grid_phase_y <= menu_grid_phase_y + 5'd1;
                        5,6,7: menu_grid_phase_y <= menu_grid_phase_y - 5'd1;
                        default: ;
                    endcase
                end
            end
        end
    end
    assign menu_grid_bgr = menu_grid_h && menu_grid_v ? fade_color :
                           menu_grid_v ? medium_color :
                           menu_grid_h ? faint_color : background_color;

    assign pixel_color = bezel_valid ? menu_grid_bgr :
        !inside_output ? 24'h000000 :
        {{4{game_pixel[1:0]}},game_pixel[4:2],game_pixel[4:2],game_pixel[4:3],
         game_pixel[7:5],game_pixel[7:5],game_pixel[7:6]};
endmodule
