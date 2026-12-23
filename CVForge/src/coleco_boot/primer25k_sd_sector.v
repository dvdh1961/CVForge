module primer25k_sd_sector #(
    parameter integer HALF_DIV = 64,
    parameter integer INIT_RETRIES = 1024,
    parameter integer TOKEN_BYTES = 16384
)(
    input wire clk, reset_n, sd_dat0,
    output reg sd_clk, sd_cmd,
    output reg sd_dat3,
    input wire catalog_hold,
    input wire request,
    input wire [31:0] lba,
    output wire ready,
    output reg byte_valid,
    output reg [8:0] byte_address,
    output reg [7:0] byte_data,
    output reg sector_done,
    output reg failed
);
    localparam POWER=0, GAP=1, SEND=2, RESPONSE=3, EXTENDED=4,
               TOKEN=5, DATA=6, CRC_HIGH=7, CRC_LOW=8, TAIL=9, STOP=10, IDLE=11;
    reg [3:0] state;
    reg [5:0] command;
    reg [3:0] byte_number;
    reg [15:0] timeout_bytes, attempts;
    reg [8:0] data_address;
    reg [31:0] extended_response;
    reg [7:0] crc_high;
    reg [31:0] sector_lba;
    assign ready = state==IDLE;
    reg [15:0] crc;
    reg [7:0] tx_byte;
    reg [7:0] tx_shift, rx_shift;
    reg [2:0] bit_number;
    reg busy, done;
    reg [15:0] divider;
    always @(posedge clk or negedge reset_n)
        if (!reset_n)
            sd_dat3 <= 1;
        else
            sd_dat3 <= state==POWER || state==GAP || state==TAIL || state==STOP || state==IDLE;

    always @* begin
        tx_byte = 8'hff;
        if (state==SEND)
            case (byte_number)
                0: tx_byte = {2'b01,command};
                1: tx_byte = command==17 ? sector_lba[31:24] : command==41 ? 8'h40 : 8'h00;
                2: tx_byte = command==17 ? sector_lba[23:16] : 0;
                3: tx_byte = command==17 ? sector_lba[15:8] : command==8 ? 8'h01 : 8'h00;
                4: tx_byte = command==17 ? sector_lba[7:0] : command==8 ? 8'haa : 8'h00;
                5: tx_byte = command==0 ? 8'h95 : command==8 ? 8'h87 : 8'h01;
                default: tx_byte = 8'hff;
            endcase
    end

    // SPI mode 0, approximately 391 kHz from the board's 50 MHz clock.
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            sd_clk<=0; sd_cmd<=1; busy<=0; done<=0; divider<=0;
            tx_shift<=0; rx_shift<=0; bit_number<=0;
        end else begin
            done<=0;
            if (!busy && !done && state!=STOP && state!=IDLE && !catalog_hold) begin
                sd_cmd<=tx_byte[7];
                tx_shift<=tx_byte;
                bit_number<=0;
                divider<=0;
                busy<=1;
            end else if (busy) begin
                if (divider==HALF_DIV-1) begin
                    divider<=0;
                    sd_clk<=!sd_clk;
                    if (!sd_clk)
                        rx_shift<={rx_shift[6:0],sd_dat0};
                    else if (bit_number==7) begin
                        busy<=0;
                        done<=1;
                    end else begin
                        bit_number<=bit_number+1'b1;
                        sd_cmd<=tx_shift[6];
                        tx_shift<={tx_shift[6:0],1'b1};
                    end
                end else divider<=divider+1'b1;
            end
        end
    end

    function [15:0] crc_byte;
        input [15:0] previous_crc;
        input [7:0] bits;
        integer i;
        reg [15:0] value;
        begin
            value=previous_crc;
            for (i=7;i>=0;i=i-1)
                value={value[14:0],1'b0} ^ ((value[15]^bits[i]) ? 16'h1021 : 16'h0000);
            crc_byte=value;
        end
    endfunction

    task fail;
        begin
            failed<=1;
            state<=STOP;
        end
    endtask
    task next_command;
        input [5:0] number;
        begin
            command<=number;
            state<=GAP;
            byte_number<=0;
        end
    endtask

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state<=POWER; command<=0; byte_number<=0; failed<=0;
            timeout_bytes<=0; attempts<=0; data_address<=0;
            extended_response<=0; crc<=0; crc_high<=0;
            sector_lba<=0; byte_valid<=0; byte_address<=0; byte_data<=0; sector_done<=0;
        end else begin
          byte_valid<=0;
          sector_done<=0;
          if (state==IDLE && request) begin
            sector_lba<=lba;
            next_command(17);
          end else if (done) begin
            case (state)
                POWER: if (byte_number==9) next_command(0);
                       else byte_number<=byte_number+1'b1;
                GAP: state<=SEND;
                SEND: if (byte_number==5) begin
                    state<=RESPONSE;
                    timeout_bytes<=0;
                end else byte_number<=byte_number+1'b1;
                RESPONSE: if (rx_shift[7]) begin
                    if (timeout_bytes==7) fail;
                    else timeout_bytes<=timeout_bytes+1'b1;
                end else case (command)
                    0: if (rx_shift==1) next_command(8); else fail;
                    8,58: if (rx_shift==(command==8 ? 8'd1 : 8'd0)) begin
                        byte_number<=0; state<=EXTENDED;
                    end else fail;
                    55: if (rx_shift==1) next_command(41); else fail;
                    41: if (rx_shift==0) next_command(58);
                        else if (rx_shift==1 && attempts<INIT_RETRIES-1) begin
                            attempts<=attempts+1'b1; next_command(55);
                        end else fail;
                    17: if (rx_shift==0) begin
                        timeout_bytes<=0; state<=TOKEN;
                    end else fail;
                    default: fail;
                endcase
                EXTENDED: begin
                    extended_response<={extended_response[23:0],rx_shift};
                    if (byte_number==3) begin
                        if (command==8 && {extended_response[3:0],rx_shift}==12'h1aa)
                            next_command(55);
                        else if (command==58 && extended_response[23:22]==2'b11)
                            state<=TAIL;
                        else fail;
                    end else byte_number<=byte_number+1'b1;
                end
                TOKEN: if (rx_shift==8'hfe) begin
                    crc<=0; data_address<=0; state<=DATA;
                end else if (rx_shift!=8'hff || timeout_bytes==TOKEN_BYTES-1)
                    fail;
                else timeout_bytes<=timeout_bytes+1'b1;
                DATA: begin
                    crc<=crc_byte(crc,rx_shift);
                    data_address<=data_address+1'b1;
                    byte_address<=data_address;
                    byte_data<=rx_shift;
                    byte_valid<=1;
                    if (data_address==511) begin
                        state<=CRC_HIGH;
                    end
                end
                CRC_HIGH: begin crc_high<=rx_shift; state<=CRC_LOW; end
                CRC_LOW: if ({crc_high,rx_shift}!=crc) fail;
                         else begin
                             sector_done<=1;
                             state<=TAIL;
                         end
                TAIL: state<=IDLE;
                default: state<=STOP;
            endcase
          end
        end
    end
endmodule
