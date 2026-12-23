// Single-request SDR SDRAM controller, 50 MHz, x16, CL2, burst length 1.
// The board forwards the opposite clock phase to the memory.
module primer25k_sdram #(
    parameter integer POWER_CYCLES=10000,
    parameter integer REFRESH_CYCLES=350
)(
    input wire clk, reset_n,
    input wire request, write,
    input wire [20:0] address,
    input wire [7:0] data_in,
    output wire ready,
    output reg initialized, done,
    output reg [7:0] data_out,
    inout wire [15:0] dq,
    output reg [12:0] addr,
    output reg [1:0] ba, dqm,
    output wire mem_clk, cs_n, ras_n, cas_n, we_n
);
    localparam NOP=4'b1111, PRE=4'b0010, REF=4'b0001, MODE=4'b0000,
               ACT=4'b0011, READ=4'b0101, WRITE=4'b0100;
    localparam POWER=0, INIT_PRE=1, INIT_REF1=2, INIT_REF2=3, INIT_MODE=4,
               IDLE=5, ACCESS=6, READ_DATA=7, RECOVER=8;
    reg [3:0] state, command;
    reg [13:0] delay_count;
    reg [8:0] refresh_count;
    reg [20:0] address_q;
    reg write_q, drive;
    reg [7:0] data_q;
    wire refresh_due=refresh_count>=REFRESH_CYCLES;
    assign ready=initialized && state==IDLE && delay_count==0 && !refresh_due;
    assign {cs_n,ras_n,cas_n,we_n}=command;
    assign mem_clk=~clk;
    assign dq=drive ? {data_q,data_q} : 16'bz;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state<=POWER; command<=NOP; delay_count<=0; refresh_count<=0;
            initialized<=0; done<=0; data_out<=0; addr<=0; ba<=0; dqm<=0;
            address_q<=0; data_q<=0; write_q<=0; drive<=0;
        end else begin
            command<=NOP;
            drive<=0;
            dqm<=0;
            done<=0;
            if (initialized && !refresh_due) refresh_count<=refresh_count+1'b1;
            if (delay_count!=0)
                delay_count<=delay_count-1'b1;
            else case (state)
                POWER: begin delay_count<=POWER_CYCLES-1; state<=INIT_PRE; end
                INIT_PRE: begin
                    addr<=13'h400; command<=PRE; delay_count<=2; state<=INIT_REF1;
                end
                INIT_REF1: begin command<=REF; delay_count<=4; state<=INIT_REF2; end
                INIT_REF2: begin command<=REF; delay_count<=4; state<=INIT_MODE; end
                INIT_MODE: begin
                    addr<=13'h020; command<=MODE; delay_count<=2; state<=IDLE;
                end
                IDLE: begin
                    initialized<=1;
                    if (refresh_due) begin
                        command<=REF; delay_count<=4; refresh_count<=0;
                    end else if (request && ready) begin
                        address_q<=address; data_q<=data_in; write_q<=write;
                        // 512 columns x16 per row, low 2 MiB in bank 0.
                        addr<={2'b00,address[20:10]};
                        ba<=0; command<=ACT; delay_count<=1; state<=ACCESS;
                    end
                end
                ACCESS: begin
                    addr<={2'b00,1'b1,1'b0,address_q[9:1]};
                    if (write_q) begin
                        dqm<=address_q[0] ? 2'b01 : 2'b10;
                        drive<=1; command<=WRITE; delay_count<=4; state<=RECOVER;
                    end else begin
                        command<=READ; delay_count<=2; state<=READ_DATA;
                    end
                end
                READ_DATA: begin
                    data_out<=address_q[0] ? dq[15:8] : dq[7:0];
                    delay_count<=2; state<=RECOVER;
                end
                RECOVER: begin done<=1; state<=IDLE; end
                default: state<=POWER;
            endcase
        end
    end
endmodule
