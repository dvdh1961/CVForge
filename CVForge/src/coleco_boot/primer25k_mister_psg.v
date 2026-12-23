module primer25k_mister_psg (
    input wire clk, reset_n, psg_enable,
    input wire write_request,
    input wire [7:0] write_data,
    output wire wait_n,
    output wire signed [13:0] audio_pcm
);
    localparam IDLE=0, BUSY=1, WAIT_READY=2, RELEASE=3, DONE=4;
    reg [2:0] state;
    reg [7:0] data;
    wire ready;
    wire select_n = !(state == BUSY || state == WAIT_READY);
    wire [13:0] core_pcm;

    // Assert Z80 WAIT as soon as the port is decoded. The PSG sees one
    // continuous write, including the native 32-enable busy interval.
    assign wait_n = !write_request || state == DONE;
    assign audio_pcm = reset_n ? $signed(core_pcm) : 14'sd0;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            data <= 0;
        end else begin
            case (state)
                IDLE: if (write_request) begin
                    data <= write_data;
                    state <= BUSY;
                end
                BUSY: if (!ready) state <= WAIT_READY;
                // The ready signal can rise before the next enabled edge
                // commits the byte. Hold both strobes and data through that edge.
                WAIT_READY: if (ready && psg_enable) state <= RELEASE;
                // The core registers WR_n at the system clock. Allow a full
                // PSG tick with WR_n high before accepting another write.
                RELEASE: if (psg_enable) state <= DONE;
                DONE: if (!write_request) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end

    sn76489_audio chip (
        .clk_i(clk), .en_clk_psg_i(psg_enable), .ce_n_i(select_n),
        .wr_n_i(select_n), .ready_o(ready), .data_i(data),
        .ch_a_o(), .ch_b_o(), .ch_c_o(), .noise_o(),
        .mix_audio_o(), .pcm14s_o(core_pcm)
    );
endmodule
