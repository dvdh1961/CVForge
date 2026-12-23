module primer25k_mister_ay (
    input wire clk, reset_n, cpu_enable, sgm_mode,
    input wire iorq_n, rd_n, wr_n,
    input wire [7:0] port_address, cpu_data,
    input wire signed [13:0] sn_pcm,
    output wire selected, wait_n,
    output wire [7:0] read_data,
    output wire signed [13:0] audio_pcm
);
    wire address_write = !wr_n && port_address == 8'h50;
    wire data_write = !wr_n && port_address == 8'h51;
    assign selected = sgm_mode && !iorq_n && !rd_n && port_address == 8'h52;
    wire request = selected || (sgm_mode && !iorq_n && (address_write || data_write));

    localparam IDLE = 2'd0, SETUP = 2'd1, ACCESS = 2'd2, DONE = 2'd3;
    reg [1:0] state;
    reg bus_bdir, bus_bc;
    reg [7:0] bus_data;
    wire bus_active = state == SETUP || state == ACCESS;
    assign wait_n = !request || state == DONE;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            bus_bdir <= 1'b0;
            bus_bc <= 1'b0;
            bus_data <= 8'h00;
        end else begin
            case (state)
                IDLE: if (request) begin
                    bus_bdir <= address_write || data_write;
                    bus_bc <= address_write || selected;
                    bus_data <= cpu_data;
                    state <= SETUP;
                end
                // The YM2149 samples bus signals before consuming them on a PSG tick.
                SETUP: state <= ACCESS;
                ACCESS: if (cpu_enable)
                    state <= DONE;
                DONE: if (!request)
                    state <= IDLE;
            endcase
        end
    end

    wire signed [13:0] ay_pcm;
    ym2149_audio ay (
        .clk_i(clk), .en_clk_psg_i(cpu_enable), .sel_n_i(1'b0),
        .reset_n_i(reset_n && sgm_mode),
        .bc_i(bus_active && bus_bc), .bdir_i(bus_active && bus_bdir),
        .data_i(bus_data), .data_r_o(read_data),
        .io_a_i(8'hff), .io_b_i(8'hff), .io_a_o(), .io_b_o(),
        .ch_a_o(), .ch_b_o(), .ch_c_o(), .mix_audio_o(), .pcm14s_o(ay_pcm)
    );

    wire signed [14:0] sum = $signed({sn_pcm[13], sn_pcm}) +
                             $signed({ay_pcm[13], ay_pcm});
    wire signed [13:0] mixed_pcm = sum > 15'sd8191 ? 14'sh1fff :
                                  sum < -15'sd8192 ? 14'sh2000 : sum[13:0];
    assign audio_pcm = sgm_mode ? mixed_pcm : sn_pcm;
endmodule
