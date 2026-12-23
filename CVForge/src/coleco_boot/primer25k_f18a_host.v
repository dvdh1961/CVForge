module primer25k_f18a_host (
    input wire clk, core_clk, video_clk, reset_n,
    input wire read_n, write_n, control, enhanced,
    input wire [7:0] data_out,
    output wire [7:0] data_in,
    output wire bus_done, bus_idle, irq_n,
    output wire sample_pixel,
    output wire [7:0] source_x, source_y, source_color
);
    (* async_reg = "true" *) reg [1:0] video_reset_sync;
    (* async_reg = "true" *) reg [1:0] core_reset_sync;
    always @(posedge video_clk or negedge reset_n)
        if (!reset_n) video_reset_sync <= 0;
        else video_reset_sync <= {video_reset_sync[0],1'b1};
    always @(posedge core_clk or negedge reset_n)
        if (!reset_n) core_reset_sync <= 0;
        else core_reset_sync <= {core_reset_sync[0],video_reset_sync[1]};

    wire native_done, native_idle, native_irq_n;
    (* async_reg = "true" *) reg [1:0] done_sync, idle_sync, irq_sync;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            done_sync <= 0;
            idle_sync <= 0;
            irq_sync <= 2'b11;
        end else begin
            done_sync <= {done_sync[0],native_done};
            idle_sync <= {idle_sync[0],native_idle};
            irq_sync <= {irq_sync[0],native_irq_n};
        end
    end
    assign bus_done = done_sync[1];
    assign bus_idle = idle_sync[1];
    assign irq_n = irq_sync[1];

    wire [9:0] raster_x, raster_y;
    wire [3:0] red, green, blue;
    f18a_core core (
        .clk_100m0_i(core_clk), .clk_25m0_i(video_clk), .reset_n_i(core_reset_sync[1]),
        .enhanced_i(enhanced), .mode_i(control), .csw_n_i(write_n), .csr_n_i(read_n), .cd_i(data_out), .cd_o(data_in),
        .int_n_o(native_irq_n), .host_done_o(native_done), .host_idle_o(native_idle),
        .x_o(raster_x), .y_o(raster_y),
        .blank_o(), .hsync_o(), .vsync_o(), .red_o(red), .grn_o(green), .blu_o(blue),
        .sprite_max_i(1'b1), .scanlines_i(1'b0),
        .spi_clk_o(), .spi_cs_o(), .spi_mosi_o(), .spi_miso_i(1'b1)
    );
    // RGB follows the reported raster X by two VGA clocks.
    wire [9:0] cropped_x = raster_x - 10'd66;
    wire [9:0] cropped_y = raster_y - 10'd48;
    assign sample_pixel = video_reset_sync[1] &&
        raster_x >= 66 && raster_x < 578 && raster_y >= 48 && raster_y < 432 &&
        !raster_x[0] && !raster_y[0];
    assign source_x = cropped_x[8:1];
    assign source_y = cropped_y[8:1];
    assign source_color = {red[3:1],green[3:1],blue[3:2]};
endmodule
