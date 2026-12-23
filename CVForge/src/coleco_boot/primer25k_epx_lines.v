module primer25k_epx_lines (
    input wire clk, reset_n,
    input wire preload, next_row,
    input wire [7:0] tile_y,
    input wire [7:0] display_x,
    input wire display_read, right_half, lower_half,
    output wire frame_read,
    output wire [15:0] frame_address,
    input wire [7:0] frame_index,
    output wire [7:0] pixel_index
);
    reg [1:0] center_slot, fill_slot;
    reg [7:0] fill_row;
    reg [8:0] fetch_column;
    reg fetching, preload_second;
    reg pipe_valid;
    reg [7:0] pipe_column;
    reg [7:0] left_pixel, center_pixel;

    function [1:0] next_slot;
        input [1:0] slot;
        begin
            next_slot = slot == 2 ? 0 : slot + 1'b1;
        end
    endfunction

    assign frame_read = fetching && fetch_column < 9'd256;
    assign frame_address = {fill_row, fetch_column[7:0]};

    // Each cache entry packs the horizontal triplet so one BSRAM read
    // provides the current pixel and both horizontal neighbors.
    wire flush = fetching && fetch_column == 9'd257;
    wire cache_write = (pipe_valid && pipe_column != 0) || flush;
    wire [7:0] cache_address = flush ? 8'd255 : pipe_column - 1'b1;
    wire [23:0] cache_data = {left_pixel, center_pixel,
                              flush ? center_pixel : frame_index};

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            center_slot <= 0;
            fill_slot <= 0;
            fill_row <= 0;
            fetch_column <= 0;
            fetching <= 0;
            preload_second <= 0;
            pipe_valid <= 0;
            pipe_column <= 0;
            left_pixel <= 0;
            center_pixel <= 0;
        end else begin
            pipe_valid <= frame_read;
            pipe_column <= fetch_column[7:0];
            if (pipe_valid) begin
                left_pixel <= pipe_column == 0 ? frame_index : center_pixel;
                center_pixel <= frame_index;
            end

            if (preload) begin
                center_slot <= 0;
                fill_slot <= 0;
                fill_row <= 0;
                fetch_column <= 0;
                fetching <= 1;
                preload_second <= 1;
            end else if (next_row) begin
                center_slot <= next_slot(center_slot);
                if (tile_y < 190) begin
                    fill_slot <= next_slot(next_slot(center_slot));
                    fill_row <= tile_y + 8'd2;
                    fetch_column <= 0;
                    fetching <= 1;
                end
            end else if (flush) begin
                if (preload_second) begin
                    preload_second <= 0;
                    fill_slot <= 1;
                    fill_row <= 1;
                    fetch_column <= 0;
                end else
                    fetching <= 0;
            end else if (fetching)
                fetch_column <= fetch_column + 1'b1;
        end
    end

    wire [71:0] line_data;
    wire [23:0] line0 = line_data[23:0], line1 = line_data[47:24], line2 = line_data[71:48];
    genvar bank;
    generate for (bank = 0; bank < 3; bank = bank + 1) begin : line_cache
        localparam [1:0] SLOT = bank;
        // One 32-bit semi-dual-port block per 24-bit line.
        wire [31:0] row;
        SDPB storage (
            .DO(row), .DI({8'b0,cache_data}),
            .CLKA(clk), .CEA(cache_write && fill_slot == SLOT),
            .CLKB(clk), .CEB(display_read),
            .RESET(1'b0), .OCE(1'b1),
            .BLKSELA(3'b000), .BLKSELB(3'b000),
            .ADA({1'b0,cache_address,5'b01111}),
            .ADB({1'b0,display_x,5'b00000})
        );
        defparam storage.READ_MODE = 1'b0;
        defparam storage.BIT_WIDTH_0 = 32;
        defparam storage.BIT_WIDTH_1 = 32;
        defparam storage.BLK_SEL_0 = 3'b000;
        defparam storage.BLK_SEL_1 = 3'b000;
        defparam storage.RESET_MODE = "SYNC";
        assign line_data[bank*24 +: 24] = row[23:0];
    end endgenerate

    wire [1:0] above_slot = next_slot(next_slot(center_slot));
    wire [1:0] below_slot = next_slot(center_slot);
    wire [23:0] triplet = center_slot == 0 ? line0[23:0] :
                          center_slot == 1 ? line1[23:0] : line2[23:0];
    wire [7:0] center = triplet[15:8];
    wire [7:0] above = tile_y == 0 ? center : above_slot == 0 ? line0[15:8] :
                       above_slot == 1 ? line1[15:8] : line2[15:8];
    wire [7:0] below = tile_y == 191 ? center : below_slot == 0 ? line0[15:8] :
                       below_slot == 1 ? line1[15:8] : line2[15:8];
    wire [7:0] horizontal = right_half ? triplet[7:0] : triplet[23:16];
    wire [7:0] vertical = lower_half ? below : above;
    assign pixel_index = above != below && triplet[23:16] != triplet[7:0] &&
                         horizontal == vertical ? horizontal : center;
endmodule
