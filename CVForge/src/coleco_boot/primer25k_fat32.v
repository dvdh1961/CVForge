module primer25k_fat32 (
    output wire catalog_hold, catalog_request, catalog_write,
    output wire [20:0] catalog_address,
    output wire [7:0] catalog_data,
    input wire catalog_ready, catalog_done,
    input wire [7:0] catalog_result,
    input wire clk, reset_n,
    input wire [11:0] pad,
    input wire page_l2,
    output wire request,
    output reg [31:0] lba,
    input wire ready, byte_valid, sector_done, failed, storage_idle,
    input wire [8:0] byte_address,
    input wire [7:0] byte_data,
    output wire rom_write,
    output wire [19:0] rom_address,
    output wire [7:0] rom_data,
    output reg [20:0] rom_size,
    output reg sgm_mode, ocm_mode,
    output reg boxxle_mode,
    output reg f18a_setting, f18a_game,
    output reg sgm_probe_allowed,
    input wire sgm_probe,
    output wire [7:0] sgm_flags,
    output reg game_ready, menu,
    output reg [2:0] selected,
    output reg [3:0] count,
    output wire [703:0] names,
    output reg [2:0] message,
    output wire [63:0] long_lengths,
    output wire name_write,
    output wire [10:0] name_address,
    output wire [7:0] name_data
) /* synthesis syn_ramstyle = "registers" */;
    localparam ISSUE=0, READ=1, CHECK=2, MENU=3, PLAY=4, ERROR=5;
    localparam FIRST=0, BPB=1, DIRECTORY=2, FAT_DIR=3, ROM=4, FAT_ROM=5;
    reg [4:0] state;
    reg [3:0] kind;
    localparam INDEX_START=12, INDEX_WAIT=13, PAGE_START=14, PAGE_WAIT=15, PAGE_WAIT_DONE=16;
    reg [11:0] previous_pad;
    reg keep_page_slot, previous_page_l2;
    reg [2:0] page_slot;
    wire [11:0] press = pad & ~previous_pad;
    wire f18a_combo = pad[6] && pad[2];
    wire old_f18a_combo = previous_pad[6] && previous_pad[2];
    wire menu_combo=pad[5] && pad[7];
    wire old_combo=previous_pad[5] && previous_pad[7];

    reg [31:0] partition, total, fat_size, root, fat_base, data_base, last_lba;
    reg [31:0] cluster, max_cluster;
    reg [15:0] bytes_per_sector, reserved;
    reg [7:0] spc, fats, partition_type;
    reg [15:0] signature;
    reg [6:0] sector_in_cluster;
    reg [12:0] directory_sectors;
    reg [15:0] page_start;
    reg has_next_page, select_last;
    reg [27:0] next_cluster;
    reg [87:0] entry_name;
    reg [31:0] entry_cluster, entry_size;
    reg [7:0] attr;
    wire [223:0] clusters;
    wire [167:0] sizes;

    reg dir_end;
    reg [20:0] position, wanted_size;
    wire [20:0] header_offset=wanted_size>21'd32768 ? wanted_size-21'd16384 : 21'd0;
    wire [23:0] file_size=entry_size[23:0];
    reg [7:0] first_byte, second_byte;
    reg [31:0] start_magic;
    reg [31:0] rom_crc;
    wire [31:0] crc = ~rom_crc;
    // ADAM+ cvbank: the OP signature and explicit Super Game Cart CRCs.
    wire known_ocm = (wanted_size==21'd131072 && crc==32'he4676d56) ||
         crc==32'h30d337e4 || crc==32'h6831ad48 ||
         crc==32'hbdae4248 || crc==32'h80586cc5 || crc==32'h6c8113c1 ||
         crc==32'hcf803ddc || crc==32'h2426c300;
    wire known_sgm_megacart = crc==32'h45345709 || crc==32'h13d53b3c;
    function header_valid;
        input [15:0] word;
        begin header_valid = word==16'h55aa || word==16'haa55; end
    endfunction
    function [31:0] crc_byte;
        input [31:0] previous;
        input [7:0] data;
        integer bit_index;
        reg [31:0] value;
        begin
            value = previous ^ {24'b0,data};
            for (bit_index=0;bit_index<8;bit_index=bit_index+1)
                value = (value >> 1) ^ (value[0] ? 32'hedb88320 : 32'd0);
            crc_byte = value;
        end
    endfunction
    wire boxxle_image = wanted_size==21'd65536 && crc==32'h62dacf07;
    wire last_header = header_valid({first_byte,second_byte});
    wire opcode_image = wanted_size>32768 &&
                        (start_magic==32'h55aa4f50 || known_ocm);
    wire [4:0] offset=byte_address[4:0];
    wire [8:0] fat_offset={cluster[6:0],2'b00};
    wire [31:0] requested_cluster={4'b0,clusters[selected*28 +: 28]};
    wire [31:0] volume_start=kind==FIRST ? 32'd0 : partition;
    wire [31:0] overhead=reserved+(fats==2 ? fat_size<<1 : fat_size);
    wire [31:0] data_start=volume_start+overhead;
    wire [2:0] cluster_shift=spc[7] ? 3'd7 : spc[6] ? 3'd6 : spc[5] ? 3'd5 :
         spc[4] ? 3'd4 : spc[3] ? 3'd3 : spc[2] ? 3'd2 : spc[1] ? 3'd1 : 3'd0;
    wire config_ok=bytes_per_sector==512 && spc!=0 && spc<=128 &&
                  (spc & (spc-1'b1))==0 && reserved!=0 && (fats==1 || fats==2) &&
                  fat_size!=0 && fat_size<32'h40000000 && total>overhead &&
                  root>=2 && root<32'h0ffffff0 && signature==16'h55aa &&
                  volume_start+total>=volume_start;
    wire [31:0] cluster_count=(total-overhead) >> cluster_shift;

    wire valid_entry=state==READ && kind==DIRECTORY && byte_valid &&
                    !failed && !dir_end && offset==31 &&
                    entry_name[7:0]!=8'he5 && (attr & 8'h18)==0 &&
                    entry_cluster>=2 && entry_cluster<=max_cluster && byte_data==0 &&
                    file_size>=2 && file_size<=24'd1048576 &&
                    (entry_name[87:64]==24'h4d4f52 || entry_name[87:64]==24'h4c4f43);
    wire save_entry=catalog_commit;
    wire [7:0] long_length;
    wire lfn_sgm;
    wire [7:0] automatic_sgm_flags;
    reg [7:0] sgm_override, detected_sgm;
    wire [7:0] default_sgm = automatic_sgm_flags | detected_sgm;
    wire sgm_combo = pad[7] && pad[2];
    wire old_sgm_combo = previous_pad[7] && previous_pad[2];
    assign sgm_flags = default_sgm ^ sgm_override;

    function short_sgm_mark;
        input [63:0] basename;
        integer i;
        begin
            short_sgm_mark = 0;
            for (i=0; i<8; i=i+1)
                if (basename[8*i +: 8] == 8'h23)
                    short_sgm_mark = 1;
        end
    endfunction
    wire lfn_write;
    wire [10:0] lfn_address;
    wire [7:0] lfn_data;
    wire catalog_busy, catalog_overflow, catalog_sorted, catalog_page_done, catalog_commit;
    wire [10:0] catalog_total;
    wire [2:0] catalog_slot;
    wire [7:0] catalog_length;
    wire catalog_sgm;
    wire [87:0] catalog_short;
    wire [27:0] catalog_cluster;
    wire [20:0] catalog_size;
    wire [7:0] catalog_name_offset;
    assign name_address = {catalog_slot,catalog_name_offset};
    assign catalog_hold = state==READ && kind==DIRECTORY &&
                          (catalog_busy || byte_valid && offset==31);

    primer25k_catalog sorted_catalog (
        .clk(clk), .reset_n(reset_n),
        .lfn_write(lfn_write), .lfn_address(lfn_address[7:0]),
        .lfn_data(lfn_data), .lfn_length(long_length),
        .entry_valid(valid_entry), .entry_sgm(long_length!=0 ? lfn_sgm : short_sgm_mark(entry_name[63:0])),
        .short_name(entry_name), .entry_cluster(entry_cluster[27:0]), .entry_size(file_size[20:0]),
        .finish_scan(state==INDEX_START), .page_request(state==PAGE_START), .page_start(page_start[9:0]),
        .hold_sd(catalog_busy), .overflow(catalog_overflow), .total(catalog_total),
        .sort_done(catalog_sorted), .page_done(catalog_page_done), .slot_commit(catalog_commit),
        .name_write(name_write), .slot(catalog_slot), .name_offset(catalog_name_offset),
        .name_data(name_data), .name_length(catalog_length), .name_sgm(catalog_sgm),
        .page_short_name(catalog_short), .page_cluster(catalog_cluster), .page_size(catalog_size),
        .mem_request(catalog_request), .mem_write(catalog_write), .mem_address(catalog_address),
        .mem_data(catalog_data), .mem_ready(catalog_ready), .mem_done(catalog_done),
        .mem_result(catalog_result)
    );
    primer25k_lfn lfn (
        .clk(clk), .reset_n(reset_n),
        .dir_byte(state==READ && kind==DIRECTORY && byte_valid && !failed && !dir_end ),
        .offset(offset), .data(byte_data), .slot(3'd0), .short_name(entry_name),
        .name_length(long_length), .sgm_mark(lfn_sgm), .write_enable(lfn_write), .write_address(lfn_address), .write_data(lfn_data)
    );
    genvar slot_index;
    generate for (slot_index=0;slot_index<8;slot_index=slot_index+1) begin : directory_slot
        localparam [3:0] SLOT=slot_index;
        reg [7:0] long_length_reg;
        reg sgm_reg;
        reg [87:0] name_reg /* synthesis syn_ramstyle = "registers" */;
        reg [27:0] cluster_reg /* synthesis syn_ramstyle = "registers" */;
        reg [20:0] size_reg /* synthesis syn_ramstyle = "registers" */;
        always @(posedge clk or negedge reset_n) begin
            if (!reset_n) begin
                sgm_reg<=0; long_length_reg<=0; name_reg<=0; cluster_reg<=0; size_reg<=0;
            end else if (save_entry && {1'b0,catalog_slot}==SLOT) begin
                sgm_reg<=catalog_sgm;
                long_length_reg<=catalog_length; name_reg<=catalog_short;
                cluster_reg<=catalog_cluster;
                size_reg<=catalog_size;
            end
        end
        assign long_lengths[slot_index*8 +: 8]=long_length_reg;
        assign names[slot_index*88 +: 88]=name_reg;
        assign clusters[slot_index*28 +: 28]=cluster_reg;
        assign sizes[slot_index*21 +: 21]=size_reg;
        assign automatic_sgm_flags[slot_index]=sgm_reg;
    end endgenerate

    assign request=state==ISSUE && ready;
    assign rom_write=state==READ && kind==ROM && byte_valid && position<wanted_size;
    assign rom_address=position[19:0];
    assign rom_data=byte_data;

    task issue;
        input [2:0] what;
        input [31:0] address;
        begin state<=ISSUE; kind<=what; lba<=address; end
    endtask
    task open_menu;
        begin
            state<=MENU;
            message<=count==0 ? 3'd3 : 3'd1;
            if (keep_page_slot && count!=0)
                selected <= {1'b0,page_slot}<count ? page_slot : count[2:0]-1'b1;
            else if (select_last && count!=0) selected<=count[2:0]-1'b1;
            keep_page_slot<=0;
            select_last<=0;
        end
    endtask
    task error;
        input [2:0] code;
        begin state<=ERROR; menu<=1; message<=code; end
    endtask
    task begin_cluster;
        input [2:0] what;
        input [31:0] number;
        input [31:0] base;
        begin
            cluster<=number;
            sector_in_cluster<=0;
            issue(what,base+((number-2)<<cluster_shift));
        end
    endtask

    task scan_page;
        input [15:0] start_entry;
        input last_item;
        begin
            page_start<=start_entry;
            
            select_last<=last_item;
            keep_page_slot<=0;
            sgm_override<=0; detected_sgm<=0;
            has_next_page<=0;
            directory_sectors<=0;
            count<=0;
            selected<=0;
            message<=7;
            state<=PAGE_START;
        end
    endtask

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state<=ISSUE; kind<=FIRST; lba<=0; previous_pad<=0;
            partition<=0; total<=0; fat_size<=0; root<=0; fat_base<=0; data_base<=0;
            cluster<=0; max_cluster<=0; last_lba<=0; bytes_per_sector<=0;
            reserved<=0; spc<=0; fats<=0; partition_type<=0; signature<=0;
            sector_in_cluster<=0; directory_sectors<=0; next_cluster<=0;
            entry_name<=0; entry_cluster<=0; entry_size<=0; attr<=0;
            dir_end<=0; position<=0; wanted_size<=0;
            page_start<=0;  keep_page_slot<=0; page_slot<=0; previous_page_l2<=0; has_next_page<=0; select_last<=0;
            first_byte<=0; second_byte<=0; rom_size<=0; game_ready<=0; sgm_mode<=0;
            ocm_mode<=0; boxxle_mode<=0; sgm_probe_allowed<=0; start_magic<=0; rom_crc<=32'hffffffff;
            sgm_override<=0; detected_sgm<=0;
            menu<=1; selected<=0; count<=0; message<=0;
            f18a_setting<=1'b1; f18a_game<=1'b1;
        end else begin
            previous_pad<=pad;
            previous_page_l2<=page_l2;
            if (state==PLAY && sgm_probe && sgm_probe_allowed) begin
                // Keep the marker attached to the slot until the page is scanned again.
                detected_sgm[selected]<=1'b1;
                sgm_mode<=1'b1;
            end
            if (failed && state!=ERROR) error(4);
            else if (catalog_overflow && state!=ERROR) error(5);
            else case (state)
                ISSUE: if (request) begin dir_end<=0; state<=READ; end
                READ: begin
                    if (byte_valid) case (kind)
                        FIRST,BPB: begin
                            case (byte_address)
                                11: bytes_per_sector[7:0]<=byte_data;
                                12: bytes_per_sector[15:8]<=byte_data;
                                13: spc<=byte_data;
                                14: reserved[7:0]<=byte_data;
                                15: reserved[15:8]<=byte_data;
                                16: fats<=byte_data;
                                450: if(kind==FIRST) partition_type<=byte_data;
                                510: signature[15:8]<=byte_data;
                                511: signature[7:0]<=byte_data;
                                default: begin end
                            endcase
                            if (byte_address>=32 && byte_address<36)
                                total[byte_address[1:0]*8 +: 8]<=byte_data;
                            if (byte_address>=36 && byte_address<40)
                                fat_size[byte_address[1:0]*8 +: 8]<=byte_data;
                            if (byte_address>=44 && byte_address<48)
                                root[byte_address[1:0]*8 +: 8]<=byte_data;
                            if (kind==FIRST && byte_address>=454 && byte_address<458)
                                partition[(byte_address-9'd454)*8 +: 8]<=byte_data;
                        end
                        DIRECTORY: if (!dir_end) begin
                            if (offset==0 && byte_data==0) dir_end<=1;
                            if (offset<11) entry_name[offset*8 +: 8]<=byte_data;
                            if (offset==11) attr<=byte_data;
                            case (offset)
                                20: entry_cluster[23:16]<=byte_data;
                                21: entry_cluster[31:24]<=byte_data;
                                26: entry_cluster[7:0]<=byte_data;
                                27: entry_cluster[15:8]<=byte_data;
                                28,29,30: entry_size[offset[1:0]*8 +: 8]<=byte_data;
                                default: begin end
                            endcase
                        end
                        FAT_DIR,FAT_ROM: if (byte_address[8:2]==fat_offset[8:2]) begin
                            if (byte_address[1:0]==3) next_cluster[27:24]<=byte_data[3:0];
                            else next_cluster[byte_address[1:0]*8 +: 8]<=byte_data;
                        end
                        ROM: if (position<wanted_size) begin
                            if (position<4)
                                start_magic<={start_magic[23:0],byte_data};
                            rom_crc<=crc_byte(rom_crc,byte_data);
                            if (position==header_offset) first_byte<=byte_data;
                            if (position==header_offset+1'b1) second_byte<=byte_data;
                            position<=position+1'b1;
                        end
                        default: begin end
                    endcase
                    if (sector_done) state<=CHECK;
                end
                CHECK: case (kind)
                    FIRST,BPB: if (config_ok && cluster_count>=65525 &&
                                  cluster_count<32'h0fffffee && root<=cluster_count+1 &&
                                  fat_size>=(cluster_count+129)/128) begin
                        fat_base<=volume_start+reserved;
                        data_base<=data_start;
                        last_lba<=volume_start+total-1;
                        max_cluster<=cluster_count+1;
                        begin_cluster(DIRECTORY,root,data_start);
                    end else if (kind==FIRST && signature==16'h55aa &&
                                 (partition_type==8'h0b || partition_type==8'h0c) &&
                                 partition!=0)
                        issue(BPB,partition);
                    else error(5);
                    DIRECTORY: begin
                        directory_sectors<=directory_sectors+1'b1;
                        if (dir_end) state<=INDEX_START;
                        else if (directory_sectors==4095) error(5);
                        else if (sector_in_cluster+8'd1<spc && lba<last_lba) begin
                            sector_in_cluster<=sector_in_cluster+1'b1;
                            issue(DIRECTORY,lba+1);
                        end else issue(FAT_DIR,fat_base+(cluster>>7));
                    end
                    FAT_DIR,FAT_ROM: begin
                        if (kind==FAT_DIR && next_cluster>=28'hffffff8) state<=INDEX_START;
                        else if (next_cluster<2 || {4'b0,next_cluster}>max_cluster ||
                                 {4'b0,next_cluster}==cluster) error(5);
                        else begin_cluster(kind==FAT_DIR ? DIRECTORY : ROM,
                                           {4'b0,next_cluster},data_base);
                    end
                    ROM: if (position==wanted_size) begin
                        if (storage_idle && (boxxle_image || opcode_image || (last_header &&
                            (wanted_size<=21'd32768 ||
                             (wanted_size & (wanted_size-21'd1))==0)))) begin
                            ocm_mode<=opcode_image;
                            boxxle_mode<=boxxle_image;
                            if (opcode_image || (known_sgm_megacart && sgm_probe_allowed)) begin
                                detected_sgm[selected]<=1'b1;
                                sgm_mode<=1'b1;
                                if (opcode_image)
                                    sgm_override[selected]<=1'b0;
                            end
                            rom_size<=wanted_size;
                            game_ready<=1;
                            menu<=0;
                            state<=PLAY;
                        end else if (storage_idle) begin
                            state<=MENU; message<=6;
                        end
                    end else if (sector_in_cluster+8'd1<spc && lba<last_lba) begin
                        sector_in_cluster<=sector_in_cluster+1'b1;
                        issue(ROM,lba+1);
                    end else issue(FAT_ROM,fat_base+(cluster>>7));
                    default: error(5);
                endcase
                INDEX_START: begin state<=INDEX_WAIT; message<=7; end
                INDEX_WAIT: if (catalog_sorted) begin
                    count<=0;
                    state<=PAGE_START;
                end
                PAGE_START: state<=PAGE_WAIT;
                PAGE_WAIT: begin
                    if (catalog_commit) count<=count+1'b1;
                    if (catalog_page_done) begin
                        has_next_page<=page_start+16'd8<{5'b0,catalog_total};
                        state<=PAGE_WAIT_DONE;
                    end
                end
                PAGE_WAIT_DONE: open_menu();
                MENU: if (count!=0) begin
                    if ((pad[8] || pad[9]) && pad[2]) begin
                        // Consume the EPX and sound shortcuts without scrolling.
                    end else if (f18a_combo) begin
                        if (!old_f18a_combo)
                            f18a_setting<=!f18a_setting;
                    end else if (sgm_combo) begin
                        if (!old_sgm_combo)
                            sgm_override[selected]<=!sgm_override[selected];
                    end else if (press[0] || (page_l2 && !previous_page_l2 && pad[0])) begin
                        if (page_l2) begin
                            if (page_start!=0) begin
                                scan_page(page_start-16'd8,1'b0);
                                keep_page_slot<=1'b1;
                                page_slot<=selected;
                            end else selected<=0;
                        end else if (selected!=0) selected<=selected-1'b1;
                        else if (page_start!=0) scan_page(page_start-16'd8,1'b1);
                    end else if (press[2] || (page_l2 && !previous_page_l2 && pad[2])) begin
                        if (page_l2) begin
                            if (has_next_page) begin
                                scan_page(page_start+16'd8,1'b0);
                                keep_page_slot<=1'b1;
                                page_slot<=selected;
                            end else selected<=count[2:0]-1'b1;
                        end else if ({1'b0,selected}+1'b1<count) selected<=selected+1'b1;
                        else if (has_next_page) scan_page(page_start+16'd8,1'b0);
                    end
                    else if (press[5] && !menu_combo) begin
                        f18a_game<=f18a_setting;
                        game_ready<=0; position<=0; wanted_size<=sizes[selected*21 +: 21];
                        sgm_mode<=sgm_flags[selected];
                        sgm_probe_allowed<=!sgm_override[selected] || sgm_flags[selected];
                        start_magic<=0; rom_crc<=32'hffffffff;
                        message<=2;
                        begin_cluster(ROM,requested_cluster,data_base);
                    end
                end
                PLAY: if (menu_combo && !old_combo) begin menu<=1; open_menu; end
                ERROR: begin end
                default: error(5);
            endcase
        end
    end
endmodule

// One 512-byte record per ROM in SDRAM $180000-$1FFFFF.
// ROM and SGM use the low memory window through $107FFF.
module primer25k_catalog (
    input wire clk, reset_n,
    input wire lfn_write,
    input wire [7:0] lfn_address, lfn_data, lfn_length,
    input wire entry_valid, entry_sgm,
    input wire [87:0] short_name,
    input wire [27:0] entry_cluster,
    input wire [20:0] entry_size,
    input wire finish_scan, page_request,
    input wire [9:0] page_start,
    output wire hold_sd, own_memory,
    output reg overflow,
    output reg [10:0] total,
    output reg sort_done, page_done, slot_commit, name_write,
    output reg [2:0] slot,
    output reg [7:0] name_offset, name_data, name_length,
    output reg name_sgm,
    output reg [87:0] page_short_name,
    output reg [27:0] page_cluster,
    output reg [20:0] page_size,
    output wire mem_request,
    output reg mem_write,
    output reg [20:0] mem_address,
    output reg [7:0] mem_data,
    input wire mem_ready, mem_done,
    input wire [7:0] mem_result
);
    localparam [10:0] NONE = 11'd1024;
    localparam [5:0] IDLE=0, FLUSH=1, SAVE=2, SORT_NEXT=3, COMPARE_INIT=4,
        READ_A=5, GOT_A=6, READ_B=7, GOT_B=8, NEXT_LO=9, NEXT_HI=10,
        NEXT_DONE=11, LINK_FIRST=12, LINK_SECOND=13, LINK_DONE=14,
        PAGE_WALK=15, PAGE_META=16, PAGE_META_BYTE=17, PAGE_NAME=18,
        PAGE_NAME_BYTE=19, PAGE_COMMIT=20, SHORT=21, TRANSFER=22, SHORT_SETUP=27,
        KEY_A=23, KEY_B=24, PREV_LINK_HIGH=25, INSERT_DONE=26;
    localparam [8:0] LEN=256, LINK=276;
    reg [5:0] state, continuation;
    reg issued;
    reg [103:0] chunk;
    reg [3:0] chunk_count;
    reg [7:0] chunk_offset;
    reg [7:0] pos, result_byte, key_a;
    reg [7:0] skip_a, skip_b;
    reg [10:0] head, inserting, previous, current, next_id;
    reg [9:0] remaining;
    reg walk_only, insert_walk;
    reg [87:0] stored_short;
    reg [27:0] stored_cluster;
    reg [20:0] stored_size;
    reg stored_sgm;
    wire [10:0] short_occupied = {
        stored_short[87:80]!=8'h20, stored_short[79:72]!=8'h20, stored_short[71:64]!=8'h20,
        stored_short[63:56]!=8'h20, stored_short[55:48]!=8'h20, stored_short[47:40]!=8'h20,
        stored_short[39:32]!=8'h20, stored_short[31:24]!=8'h20, stored_short[23:16]!=8'h20,
        stored_short[15:8]!=8'h20, stored_short[7:0]!=8'h20
    };
    wire [3:0] base_length = short_occupied[7] ? 4'd8 : short_occupied[6] ? 4'd7 :
        short_occupied[5] ? 4'd6 : short_occupied[4] ? 4'd5 : short_occupied[3] ? 4'd4 :
        short_occupied[2] ? 4'd3 : short_occupied[1] ? 4'd2 : 4'd1;
    
    reg [7:0] record_length;
    reg [7:0] metadata_byte;
    wire lower_ascii = result_byte >= "a" && result_byte <= "z";
    wire lower_latin = result_byte >= 8'he0 && result_byte <= 8'hfe && result_byte != 8'hf7;
    wire [7:0] folded = lower_ascii || lower_latin ? result_byte-8'd32 : result_byte;
    wire skip_char = folded == "#" || (pos==0 && folded == " ");
    // Backpressure is applied only between bytes of a directory sector.
    assign hold_sd = lfn_write || entry_valid || state != IDLE || chunk_count != 0;
    assign own_memory = state == TRANSFER;
    assign mem_request = own_memory && !issued;

    task transfer;
        input wr;
        input [10:0] record;
        input [8:0] address;
        input [7:0] value;
        input [5:0] resume;
        begin
            mem_address <= {2'b11,record[9:0],address};
            mem_write <= wr;
            mem_data <= value;
            issued <= 0;
            continuation <= resume;
            state <= TRANSFER;
        end
    endtask

    always @* begin
        case (pos)
            0: metadata_byte=record_length;
            1: metadata_byte={7'b0,stored_sgm};
            2: metadata_byte=stored_cluster[7:0];
            3: metadata_byte=stored_cluster[15:8];
            4: metadata_byte=stored_cluster[23:16];
            5: metadata_byte={4'b0,stored_cluster[27:24]};
            6: metadata_byte=stored_size[7:0];
            7: metadata_byte=stored_size[15:8];
            8: metadata_byte={3'b0,stored_size[20:16]};
            default: metadata_byte=stored_short[(pos-8'd9)*8 +: 8];
        endcase
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state<=IDLE; total<=0; overflow<=0; chunk_count<=0; head<=NONE;
            sort_done<=0; page_done<=0; slot_commit<=0; name_write<=0; issued<=0;
        end else begin
            sort_done<=0; page_done<=0; slot_commit<=0; name_write<=0;
            case (state)
                IDLE: if (lfn_write && total<NONE) begin
                    if (chunk_count==0) chunk_offset<=lfn_address;
                    chunk[chunk_count*8 +: 8]<=lfn_data;
                    chunk_count<=chunk_count+1'b1;
                end else if (chunk_count!=0) state<=FLUSH;
                else if (entry_valid) begin
                    if (total==NONE) overflow<=1;
                    else begin
                        pos<=0; record_length<=lfn_length;
                        stored_short<=short_name; stored_cluster<=entry_cluster;
                        stored_size<=entry_size; stored_sgm<=entry_sgm;
                        state<=lfn_length==0 ? SHORT_SETUP : SAVE;
                    end
                end else if (finish_scan) begin
                    head<=NONE; inserting<=0; state<=SORT_NEXT;
                end else if (page_request) begin
                    current<=head; remaining<=page_start; slot<=0; state<=PAGE_WALK;
                end
                TRANSFER: if (!issued && mem_ready) issued<=1;
                else if (issued && mem_done) begin result_byte<=mem_result; state<=continuation; end
                FLUSH: if (chunk_count==0) state<=IDLE;
                else begin
                    transfer(1,total,{1'b0,chunk_offset},chunk[7:0],FLUSH);
                    chunk_offset<=chunk_offset+1'b1; chunk<=chunk>>8; chunk_count<=chunk_count-1'b1;
                end
                SHORT_SETUP: begin record_length<={4'b0,base_length}+8'd4; state<=SHORT; end
                SHORT: if (pos==record_length) begin pos<=0; state<=SAVE; end
                else begin
                    transfer(1,total,{1'b0,pos},
                        pos<base_length ? stored_short[pos*8 +: 8] : pos==base_length ? "." :
                        stored_short[(pos-{4'b0,base_length}+8'd7)*8 +: 8],SHORT);
                    pos<=pos+1'b1;
                end
                SAVE: if (pos==8'd20) begin total<=total+1'b1; state<=IDLE; end
                else begin
                    transfer(1,total,LEN+{1'b0,pos},metadata_byte,SAVE); pos<=pos+1'b1;
                end
                // Stable linked insertion sort. Equal names keep FAT order.
                SORT_NEXT: if (inserting==total) begin sort_done<=1; state<=IDLE; end
                else begin
                    current<=head; previous<=NONE;
                    if (head==NONE) state<=LINK_FIRST;
                    else state<=COMPARE_INIT;
                end
                COMPARE_INIT: begin
                    pos<=0; skip_a<=0; skip_b<=0; walk_only<=0; insert_walk<=1;
                    transfer(0,inserting,LEN,0,READ_A);
                end
                READ_A: begin
                    record_length<=result_byte;
                    transfer(0,current,LEN,0,GOT_A);
                end
                GOT_A: begin
                    name_length<=result_byte;
                    state<=READ_B;
                end
                READ_B: begin
                    if ({1'b0,pos}+{1'b0,skip_a} >= {1'b0,record_length}) begin
                        key_a<=0; state<=GOT_B;
                    end else transfer(0,inserting,{1'b0,pos+skip_a},0,KEY_A);
                end
                KEY_A: if (skip_char) begin skip_a<=skip_a+1'b1; state<=READ_B; end
                else begin key_a<=folded; state<=GOT_B; end
                GOT_B: if ({1'b0,pos}+{1'b0,skip_b} >= {1'b0,name_length}) state<=NEXT_LO;
                else transfer(0,current,{1'b0,pos+skip_b},0,KEY_B);
                KEY_B: if (skip_char) begin skip_b<=skip_b+1'b1; state<=GOT_B; end
                else if (key_a<folded) state<=LINK_FIRST;
                else if (key_a>folded) state<=NEXT_LO;
                else begin pos<=pos+1'b1; state<=READ_B; end
                NEXT_LO: transfer(0,current,LINK,0,NEXT_HI);
                NEXT_HI: begin
                    next_id[7:0]<=result_byte; transfer(0,current,LINK+9'd1,0,NEXT_DONE);
                end
                NEXT_DONE: begin
                    current<={result_byte[2:0],next_id[7:0]};
                    if (insert_walk) begin
                        previous<=current;
                        state<={result_byte[2:0],next_id[7:0]}==NONE ? LINK_FIRST : COMPARE_INIT;
                    end else if (walk_only) begin remaining<=remaining-1'b1; state<=PAGE_WALK; end
                    else begin slot<=slot+1'b1; state<=PAGE_WALK; end
                end
                LINK_FIRST: transfer(1,inserting,LINK,current[7:0],LINK_SECOND);
                LINK_SECOND: transfer(1,inserting,LINK+9'd1,{5'b0,current[10:8]},LINK_DONE);
                LINK_DONE: if (previous==NONE) begin
                    head<=inserting; inserting<=inserting+1'b1; state<=SORT_NEXT;
                end else transfer(1,previous,LINK,inserting[7:0],PREV_LINK_HIGH);
                PREV_LINK_HIGH: transfer(1,previous,LINK+9'd1,{5'b0,inserting[10:8]},INSERT_DONE);
                INSERT_DONE: begin inserting<=inserting+1'b1; state<=SORT_NEXT; end
                PAGE_WALK: if (current==NONE) begin page_done<=1; state<=IDLE; end
                else if (remaining!=0) begin walk_only<=1; insert_walk<=0; state<=NEXT_LO; end
                else begin pos<=0; state<=PAGE_META; end
                PAGE_META: if (pos==8'd20) begin pos<=0; state<=PAGE_NAME; end
                else transfer(0,current,LEN+{1'b0,pos},0,PAGE_META_BYTE);
                PAGE_META_BYTE: begin
                    case (pos)
                        0: name_length<=result_byte;
                        1: name_sgm<=result_byte[0];
                        2: page_cluster[7:0]<=result_byte;
                        3: page_cluster[15:8]<=result_byte;
                        4: page_cluster[23:16]<=result_byte;
                        5: page_cluster[27:24]<=result_byte[3:0];
                        6: page_size[7:0]<=result_byte;
                        7: page_size[15:8]<=result_byte;
                        8: page_size[20:16]<=result_byte[4:0];
                        default: page_short_name[(pos-8'd9)*8 +: 8]<=result_byte;
                    endcase
                    pos<=pos+1'b1; state<=PAGE_META;
                end
                PAGE_NAME: if (pos==name_length) state<=PAGE_COMMIT;
                else transfer(0,current,{1'b0,pos},0,PAGE_NAME_BYTE);
                PAGE_NAME_BYTE: begin
                    name_write<=1; name_offset<=pos; name_data<=result_byte;
                    pos<=pos+1'b1; state<=PAGE_NAME;
                end
                PAGE_COMMIT: begin
                    slot_commit<=1;
                    if (slot==7) begin page_done<=1; state<=IDLE; end
                    else begin insert_walk<=0; walk_only<=0; state<=NEXT_LO; end
                end
                default: state<=IDLE;
            endcase
        end
    end
endmodule
