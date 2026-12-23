module primer25k_lfn (
    input wire clk, reset_n, dir_byte,
    input wire [4:0] offset,
    input wire [7:0] data,
    input wire [2:0] slot,
    input wire [87:0] short_name,
    output wire [7:0] name_length,
    output wire sgm_mark,
    output wire write_enable,
    output wire [10:0] write_address,
    output wire [7:0] write_data
);
    reg [7:0] ordinal, attr, checksum, type_byte;
    reg [15:0] first_cluster;
    reg [103:0] chunk, pending_chars;
    reg [7:0] low_byte;
    reg [3:0] char_index, chunk_length;
    reg chunk_ended, chunk_bad, padding_seen;
    reg active, chain_hash, chunk_hash;
    reg [4:0] expected;
    reg [7:0] chain_checksum, chain_length;
    reg [2:0] pending_slot;
    reg [7:0] pending_base;
    reg [3:0] pending_count, pending_index;
    wire [4:0] sequence_number=ordinal[4:0];
    wire [8:0] chunk_base=(sequence_number-9'd1)*9'd13;
    wire last_chunk=ordinal[6];
    wire [8:0] full_length=chunk_base+chunk_length;

    function [7:0] short_checksum;
        input [87:0] bytes;
        integer i;
        reg [7:0] value;
        begin
            value=0;
            for(i=0;i<11;i=i+1)
                value={value[0],value[7:1]}+bytes[i*8 +: 8];
            short_checksum=value;
        end
    endfunction

    assign name_length=active && expected==0 && chain_checksum==short_checksum(short_name)
                       ? chain_length : 8'd0;
    assign sgm_mark=name_length!=0 && chain_hash;
    assign write_enable=pending_index<pending_count;
    assign write_address={pending_slot,pending_base+{4'b0,pending_index}};
    assign write_data=pending_chars[7:0];

    wire low_pos=(offset>=1 && offset<=9 && offset[0]) ||
                 (offset>=14 && offset<=24 && !offset[0]) || offset==28 || offset==30;
    wire high_pos=(offset>=2 && offset<=10 && !offset[0]) ||
                  (offset>=15 && offset<=25 && offset[0]) || offset==29 || offset==31;
    wire [15:0] codepoint={data,low_byte};
    wire [7:0] printable=(data==0 && (low_byte>=32 && low_byte<=126 || low_byte>=160)) ? low_byte : 8'h3f;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            ordinal<=0; attr<=0; checksum<=0; type_byte<=0; first_cluster<=0;
            chunk<=0; pending_chars<=0; low_byte<=0; char_index<=0; chunk_length<=0;
            chunk_ended<=0; chunk_bad<=0; padding_seen<=0;
            active<=0; chain_hash<=0; chunk_hash<=0; expected<=0; chain_checksum<=0; chain_length<=0;
            pending_slot<=0; pending_base<=0; pending_count<=0; pending_index<=0;
        end else begin
            if (write_enable) begin
                pending_chars<=pending_chars>>8;
                pending_index<=pending_index+1'b1;
            end
            if (dir_byte) begin
                case(offset)
                    0: begin
                        ordinal<=data; char_index<=0; chunk_length<=0;
                        chunk_ended<=0; chunk_bad<=0; padding_seen<=0; chunk_hash<=0;
                    end
                    11: attr<=data;
                    12: type_byte<=data;
                    13: checksum<=data;
                    26: first_cluster[7:0]<=data;
                    27: first_cluster[15:8]<=data;
                    default: begin end
                endcase
                if (low_pos) low_byte<=data;
                if (high_pos) begin
                    if (codepoint==16'h0023) chunk_hash<=1;
                    chunk[char_index*8 +: 8]<=printable;
                    char_index<=char_index+1'b1;
                    if (codepoint==0 && !chunk_ended && !padding_seen)
                        chunk_ended<=1;
                    else if (codepoint==16'hffff && chunk_ended)
                        padding_seen<=1;
                    else if (chunk_ended || codepoint==16'hffff)
                        chunk_bad<=1;
                    else
                        chunk_length<=chunk_length+1'b1;
                end
                if (offset==31) begin
                    if (attr==8'h0f && type_byte==0 && first_cluster==0 &&
                        !ordinal[7] && !ordinal[5] && sequence_number>=1 &&
                        sequence_number<=20 && !chunk_bad &&
                        (last_chunk || (active && expected==sequence_number &&
                                        checksum==chain_checksum && chunk_length==12 &&
                                        codepoint!=0 && codepoint!=16'hffff))) begin
                        // The final UTF-16 word is still on the bus at byte 31.
                        if (last_chunk && ((chunk_ended && codepoint!=16'hffff) ||
                            (!chunk_ended && codepoint==16'hffff) ||
                            full_length+(codepoint!=0 && !chunk_ended)>255 ||
                            full_length+(codepoint!=0 && !chunk_ended)==0))
                            active<=0;
                        else begin
                            active<=1;
                            expected<=sequence_number-1'b1;
                            chain_hash<=(!last_chunk && chain_hash) || chunk_hash || codepoint==16'h0023;
                            chain_checksum<=checksum;
                            if(last_chunk) chain_length<=full_length[7:0]+
                                (codepoint!=0 && !chunk_ended);
                            pending_chars<={printable,chunk[95:0]};
                            pending_slot<=slot;
                            pending_base<=chunk_base[7:0];
                            pending_index<=0;
                            pending_count<=chunk_length+(codepoint!=0 && !chunk_ended);
                        end
                    end else begin
                        active<=0;
                        expected<=0;
                    end
                end
            end
        end
    end
endmodule
