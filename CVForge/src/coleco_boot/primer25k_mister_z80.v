module primer25k_mister_z80 (
    input wire opcode_keypad,
    input wire clk, reset_n, f18a_done, f18a_irq_n,
    input wire [11:0] pad,
    input wire [11:0] pad2,
    output wire vdp_enable,
    output wire vdp_read_n, vdp_write_n, vdp_control_port,
    output wire [7:0] vdp_data_out,
    input wire [7:0] vdp_data_in,
    input wire vdp_idle,
    output wire signed [13:0] audio_pcm,
    output wire [3:0] amidar_ay_trace,
    input wire ext_selected, ext_wait_n, sgm_mode,
    input wire [7:0] ext_result,
    output wire [15:0] z80_addr,
    output wire [7:0] z80_out,
    output wire z80_mreq_n, z80_iorq_n, z80_rd_n, z80_wr_n
);
    wire [15:0] cpu_address;
    wire iorq_n, mreq_n, rd_n, wr_n;
    wire [7:0] memory_data, pad_data, cpu_out;
    wire vdp_selected = !iorq_n && cpu_address[7:5] == 3'b101;
    wire request = vdp_selected && (!rd_n || !wr_n);

    // 10.738635 MHz average from the board's 50 MHz clock.
    reg [23:0] vdp_phase;
    assign vdp_enable = vdp_phase >= 24'd7852273;
    always @(posedge clk or negedge reset_n)
        if (!reset_n)
            vdp_phase <= 0;
        else if (vdp_enable)
            vdp_phase <= vdp_phase - 24'd7852273;
        else
            vdp_phase <= vdp_phase + 24'd2147727;

    // Clock-enable only the CPU and its bus sequencer. The VDP, USB,
    // memory and external NMI generator continue to use their existing clocks.
    reg [23:0] cpu_phase;
    wire cpu_enable = cpu_phase >= 24'd9284091;
    always @(posedge clk or negedge reset_n)
        if (!reset_n)
            cpu_phase <= 0;
        else if (cpu_enable)
            cpu_phase <= cpu_phase - 24'd9284091;
        else
            cpu_phase <= cpu_phase + 24'd715909;

    reg [2:0] state;
    localparam IDLE=0, ACTIVE=1, SAMPLE=2, RELEASE=3, WAIT_VRAM=4, DONE=5;
    reg access_read, access_control;
    reg [7:0] access_data, result;
    wire active = state == ACTIVE || state == SAMPLE;
    
    wire psg_request = !iorq_n && !wr_n && cpu_address[7:5] == 3'b111;
    wire psg_wait_n, ay_wait_n, ay_selected;
    wire [7:0] ay_read_data;
    wire signed [13:0] sn_pcm;
    wire wait_n = (!request || state == DONE) && psg_wait_n && ext_wait_n && ay_wait_n;
    primer25k_mister_psg psg (
        .clk(clk), .reset_n(reset_n), .psg_enable(cpu_enable),
        .write_request(psg_request), .write_data(cpu_out),
        .wait_n(psg_wait_n), .audio_pcm(sn_pcm)
    );
    primer25k_mister_ay sgm_audio (
        .clk(clk), .reset_n(reset_n), .cpu_enable(cpu_enable), .sgm_mode(sgm_mode),
        .iorq_n(iorq_n), .rd_n(rd_n), .wr_n(wr_n),
        .port_address(cpu_address[7:0]), .cpu_data(cpu_out), .sn_pcm(sn_pcm),
        .selected(ay_selected), .wait_n(ay_wait_n), .read_data(ay_read_data),
        .audio_pcm(audio_pcm)
    );
    assign vdp_read_n = !(active && access_read);
    assign vdp_write_n = !(active && !access_read);
    assign vdp_control_port = access_control;
    assign vdp_data_out = access_data;

    // Keep a VDP access asserted until the native F18A has the read result.
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            access_read <= 0;
            access_control <= 0;
            access_data <= 0;
            result <= 0;
        end else begin
            case (state)
                IDLE: if (request && vdp_idle) begin
                    access_read <= !rd_n;
                    access_control <= cpu_address[0];
                    access_data <= cpu_out;
                    state <= ACTIVE;
                end
                ACTIVE: if (f18a_done) begin
                    result <= vdp_data_in;
                    state <= WAIT_VRAM;
                end
                WAIT_VRAM: if (vdp_idle) state <= DONE;
                DONE: if (!request) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end

    reg [3:0] amidar_ay_seen;
    assign amidar_ay_trace = amidar_ay_seen;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            amidar_ay_seen <= 0;
        else if (cpu_enable && wait_n && ay_selected) begin
            amidar_ay_seen[0] <= 1'b1;
            if (ay_read_data == 8'haa) amidar_ay_seen[1] <= 1'b1;
            else if (ay_read_data == 8'h55) amidar_ay_seen[2] <= 1'b1;
            else amidar_ay_seen[3] <= 1'b1;
        end
    end
    wire [7:0] cpu_in = iorq_n ? (ext_selected ? ext_result : memory_data) : vdp_selected ? result : ay_selected ? ay_read_data : pad_data;
    assign z80_addr=cpu_address;
    assign z80_out=cpu_out;
    assign {z80_mreq_n,z80_iorq_n,z80_rd_n,z80_wr_n}={mreq_n,iorq_n,rd_n,wr_n};
    primer25k_memory memory (
        .clk(clk), .address(cpu_address), .data_in(cpu_out),
        .write_ram(reset_n && !mreq_n && !wr_n && cpu_address[15:13] == 3'b011),
        .data_out(memory_data)
    );
    primer25k_joy_port joy_port (
        .opcode_keypad(opcode_keypad),
        .clk(clk), .reset_n(reset_n), .io_write(!iorq_n && !wr_n),
        .address(cpu_address[7:0]), .pad(pad), .pad2(pad2), .data(pad_data)
    );
    tv80s cpu (
        .clk(clk), .clock_enable(cpu_enable), .reset_n(reset_n), .wait_n(wait_n),
        .int_n(1'b1), .nmi_n(f18a_irq_n), .busrq_n(1'b1),
        .A(cpu_address), .di(cpu_in), .do(cpu_out), .iorq_n(iorq_n),
        .mreq_n(mreq_n), .rd_n(rd_n), .wr_n(wr_n)
    );
endmodule
