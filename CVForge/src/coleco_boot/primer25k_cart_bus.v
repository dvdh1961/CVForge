// The loader has exclusive write access while the Z80 is held in reset.
module primer25k_cart_bus (
    input wire clk, reset_n, game_reset_n,
    input wire rom_write,
    input wire [19:0] rom_address,
    input wire [7:0] rom_data,
    input wire [20:0] rom_size,
    input wire sgm_mode, ocm_mode, boxxle_mode,
    input wire [15:0] cpu_address,
    input wire [7:0] cpu_out,
    input wire mreq_n, iorq_n, rd_n, wr_n,
    output wire selected, wait_n,
    output wire [7:0] read_data,
    output wire mem_request, mem_write,
    output wire [20:0] mem_address,
    output wire [7:0] mem_data,
    input wire mem_ready, mem_done,
    input wire [7:0] mem_result,
    output wire loader_idle,
    output reg loader_error
);
    reg [7:0] cart_read_data;
    reg [5:0] bank;
    reg [6:0] ocm_banks [0:3] /* synthesis syn_ramstyle = "registers" */;
    // ADAM+ superGameCartSetup: mask per SGC flash size.
    wire [6:0] ocm_mask = rom_size <= 21'd131072 ? 7'h0f :
                          rom_size <= 21'd262144 ? 7'h1f :
                          rom_size <= 21'd524288 ? 7'h3f : 7'h7f;
    wire ocm_register = ocm_mode && cpu_address[15] && cpu_address[12:2]==11'h7ff;
    wire [1:0] ocm_window = cpu_address[14:13];
    // $xFFC, $xFFD, $xFFE, $xFFF select windows 1, 2, 3, 0.
    wire [1:0] ocm_target = cpu_address[1:0] + 2'd1;
    reg sgm_upper, sgm_lower;
    reg pending;
    reg [19:0] pending_address;
    reg [7:0] pending_data;
    reg loader_inflight;
    reg [1:0] cpu_state;
    localparam IDLE=0, ACCESS=1, DONE=2;
    reg io_previous, boot_pending;
    wire io_write=!iorq_n && !wr_n;
    wire banked=!ocm_mode && !boxxle_mode && rom_size>21'd32768;
    wire [5:0] last_bank=rom_size[19:14]-1'b1;
    wire [5:0] bank_select=cpu_address[5:0] & last_bank;
    wire selecting=banked && cpu_address[15:6]==10'h3ff;
    wire box_bank_write=boxxle_mode && !wr_n &&
        (cpu_address==16'hff90 || cpu_address==16'hffa0 || cpu_address==16'hffb0);
    wire box_pin_write=boxxle_mode && !wr_n &&
        cpu_address[15:6]==10'h3ff && cpu_address[3:0]==4'b0;
    wire box_pin_read=boxxle_mode && !rd_n && cpu_address==16'hff80;
    wire [19:0] mapped=boxxle_mode ?
        {4'b0,(cpu_address[14] ? bank[1:0] : 2'b0),cpu_address[13:0]} :
        ocm_mode ? {ocm_banks[ocm_window],cpu_address[12:0]} :
        banked ?
        {cpu_address[14] ? (selecting ? bank_select : bank) : last_bank,cpu_address[13:0]} :
        {5'b00000,cpu_address[14:0]};
    wire sgm_ram=sgm_mode &&
                  (cpu_address<16'h2000 ? sgm_lower : (sgm_upper || sgm_lower || (boot_pending && ocm_mode)) && cpu_address<16'h8000);
    wire cart=cpu_address[15];
    wire cpu_request=game_reset_n && !mreq_n && (cart && (!rd_n || !wr_n && (selecting || ocm_register || box_bank_write || box_pin_write)) ||
                                                               sgm_ram && (!rd_n || !wr_n));
    // Opcode $7F switches the entire $0000-$1FFF window from BIOS to RAM.
    // Keep the first 4 KiB in two BSRAM blocks. The remainder uses SDRAM.
    wire opcode_low_ram = ocm_mode && sgm_mode && sgm_lower && cpu_address < 16'h1000;
    wire low_access = opcode_low_ram && cpu_request && cpu_state == IDLE;
    wire [15:0] low_data;
    reg low_bank_q;
    always @(posedge clk)
        if (low_access && !rd_n)
            low_bank_q <= cpu_address[11];

    genvar low_bank;
    generate for (low_bank=0; low_bank<2; low_bank=low_bank+1) begin : opcode_ram_page
        localparam PAGE = low_bank;
        wire [15:0] page_data;
        wire page_access = low_access && cpu_address[11] == PAGE;
        DPB low_ram (
            .DOA(), .DOB(page_data), .CLKA(clk), .CLKB(clk),
            .OCEA(1'b1), .OCEB(1'b1),
            .CEA(page_access && !wr_n), .CEB(page_access && !rd_n),
            .RESETA(1'b0), .RESETB(1'b0), .WREA(1'b1), .WREB(1'b0),
            .BLKSELA(3'b0), .BLKSELB(3'b0),
            .ADA({cpu_address[10:0],3'b0}), .ADB({cpu_address[10:0],3'b0}),
            .DIA({8'b0,cpu_out}), .DIB(16'b0)
        );
        defparam low_ram.READ_MODE0 = 1'b0;
        defparam low_ram.READ_MODE1 = 1'b0;
        defparam low_ram.WRITE_MODE0 = 2'b00;
        defparam low_ram.WRITE_MODE1 = 2'b00;
        defparam low_ram.BIT_WIDTH_0 = 8;
        defparam low_ram.BIT_WIDTH_1 = 8;
        defparam low_ram.BLK_SEL_0 = 3'b000;
        defparam low_ram.BLK_SEL_1 = 3'b000;
        defparam low_ram.RESET_MODE = "SYNC";
        assign low_data[low_bank*8 +: 8] = page_data[7:0];
    end endgenerate

    assign read_data = opcode_low_ram ? low_data[{low_bank_q,3'b000} +: 8] : cart_read_data;

    wire mapped_valid=!cart || {1'b0,mapped}<rom_size;
    assign selected=cart || sgm_ram;
    assign wait_n=!cpu_request || cpu_state==DONE;
    wire eep_sda, eep_busy, eep_request, eep_write;
    wire [14:0] eep_address;
    wire [7:0] eep_data;
    wire eep_bus = eep_request && !pending && !loader_inflight && cpu_state!=ACCESS;
    primer25k_boxxle_eeprom boxxle_backup (
        .clk(clk), .reset_n(reset_n), .enabled(boxxle_mode && game_reset_n),
        .pin_write(box_pin_write && cpu_request && cpu_state==IDLE && !eep_busy),
        .pin_select(cpu_address[5:4]), .sda(eep_sda), .busy(eep_busy),
        .request(eep_request), .write(eep_write), .address(eep_address), .data(eep_data),
        .ready(eep_bus && mem_ready), .done(mem_done), .result(mem_result)
    );
    assign mem_request=pending || eep_bus || (cpu_request && !eep_busy && !box_pin_read && cpu_state==IDLE && !loader_inflight && !opcode_low_ram &&
                       mapped_valid && (!rd_n || sgm_ram));
    assign mem_write=pending || (eep_bus ? eep_write : sgm_ram && !wr_n);
    assign mem_address=pending ? {1'b0,pending_address} :
                       eep_bus ? {6'b100010,eep_address} :
                       sgm_ram ? {6'b100000,cpu_address[14:0]} : {1'b0,mapped};
    assign mem_data=pending ? pending_data : eep_bus ? eep_data : cpu_out;
    assign loader_idle=!pending && !loader_inflight && !rom_write;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            pending<=0; pending_address<=0; pending_data<=0;
            loader_inflight<=0; loader_error<=0;
        end else begin
            if (mem_done) loader_inflight<=0;
            if (pending && mem_ready) begin pending<=0; loader_inflight<=1; end
            if (rom_write) begin
                if (pending && !mem_ready)
                    loader_error<=1;
                else begin
                    pending<=1; pending_address<=rom_address; pending_data<=rom_data;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (!game_reset_n) begin
            bank<=0; sgm_upper<=0; boot_pending<=1'b1;
            ocm_banks[0]<=7'd0; ocm_banks[1]<=7'd3;
            ocm_banks[2]<=7'd2; ocm_banks[3]<=7'd1; sgm_lower<=0; io_previous<=0;
            cpu_state<=IDLE; cart_read_data<=8'hff;
        end else begin
            // ADAM+ soft reset writes $01 to SGM port $53.
            // Sample the loaded cartridge's flags after game reset releases.
            if (boot_pending) begin
                boot_pending<=1'b0;
                sgm_upper<=ocm_mode && sgm_mode;
            end
            io_previous<=io_write;
            if (sgm_mode && io_write && !io_previous) begin
                if(cpu_address[7:0]==8'h53) sgm_upper<=cpu_out[0];
                if(cpu_address[7:5]==3'b011) sgm_lower<=!cpu_out[1];
            end
            case (cpu_state)
                IDLE: if (cpu_request && !eep_busy) begin
                    if (box_pin_read) begin
                        cart_read_data<={7'b0,eep_sda};
                        cpu_state<=DONE;
                    end else if (opcode_low_ram) begin
                        cpu_state<=DONE;
                    end else if (!mapped_valid || (cart && rd_n)) begin
                        cart_read_data<=8'hff;
                        if(selecting) bank<=bank_select;
                        if(box_bank_write) bank<={4'b0,cpu_address[5:4]};
                        if(ocm_register && !wr_n)
                            ocm_banks[ocm_target]<=cpu_out[6:0] & ocm_mask;
                        cpu_state<=DONE;
                    end else if (!pending && !loader_inflight && mem_ready) begin
                        if(selecting) bank<=bank_select;
                        cpu_state<=ACCESS;
                    end
                end
                ACCESS: if(mem_done) begin cart_read_data<=mem_result; cpu_state<=DONE; end
                DONE: if(!cpu_request) cpu_state<=IDLE;
                default: cpu_state<=IDLE;
            endcase
        end
    end
endmodule

// 24C256 bus protocol backed by volatile SDRAM. Deselect resets the pins.
module primer25k_boxxle_eeprom (
    input wire clk, reset_n, enabled, pin_write,
    input wire [1:0] pin_select,
    output wire sda, busy, request,
    output wire write,
    output wire [14:0] address,
    output reg [7:0] data,
    input wire ready, done,
    input wire [7:0] result
);
    localparam IDLE=0, DEVICE=1, ADDR_H=2, ADDR_L=3, DATA=4,
               ACK_FALL=5, ACK_RISE=6, ACK_END=7, SEND=8,
               SEND_END=9, MASTER_ACK=10, MASTER_FALL=11;
    reg scl, master_sda, drive_low;
    reg [3:0] phase, after_ack;
    reg [2:0] bit_count;
    reg [7:0] shift, read_byte;
    reg [14:0] pointer, transfer_address, clear_address;
    reg reading, initialized, pending, inflight, writing;
    wire start = pin_select==2 && master_sda && scl;
    wire stop = pin_select==3 && !master_sda && scl;
    wire rise = pin_select==1 && !scl;
    wire fall = pin_select==0 && scl;
    wire [7:0] received = {shift[6:0],master_sda};
    assign sda = master_sda && !drive_low;
    assign busy = (enabled && !initialized) || pending || inflight;
    assign request = !inflight && ((enabled && !initialized) || pending);
    assign write = !initialized || writing;
    assign address = initialized ? transfer_address : clear_address;

    task fetch;
        input [14:0] location;
        begin
            transfer_address<=location; writing<=0; pending<=1;
        end
    endtask

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            initialized<=0; clear_address<=0; pending<=0; inflight<=0;
            data<=8'hff; read_byte<=8'hff; pointer<=0;
            scl<=1; master_sda<=1; drive_low<=0; phase<=IDLE; bit_count<=0;
        end else begin
            if (request && ready) begin inflight<=1; pending<=0; end
            if (inflight && done) begin
                inflight<=0;
                if (!initialized) begin
                    if (&clear_address) initialized<=1;
                    else clear_address<=clear_address+1'b1;
                end else if (!writing) begin
                    read_byte<=result;
                    drive_low<=!result[7];
                end
            end
            if (!enabled) begin
                scl<=1; master_sda<=1; drive_low<=0; phase<=IDLE; pointer<=0;
            end else if (pin_write) begin
                if (pin_select[1]) master_sda<=pin_select[0];
                else scl<=pin_select[0];
                if (start || stop) begin
                    drive_low<=0; bit_count<=0;
                    phase<=start ? DEVICE : IDLE;
                end else case (phase)
                    DEVICE, ADDR_H, ADDR_L, DATA: if (rise) begin
                        shift<=received;
                        bit_count<=bit_count+1'b1;
                        if (&bit_count) begin
                            if (phase==DEVICE && received[7:1]!=7'h50)
                                phase<=IDLE;
                            else begin
                                phase<=ACK_FALL;
                                case (phase)
                                    DEVICE: after_ack<=received[0] ? SEND : ADDR_H;
                                    ADDR_H: begin pointer[14:8]<=received[6:0]; after_ack<=ADDR_L; end
                                    ADDR_L: begin pointer[7:0]<=received; after_ack<=DATA; end
                                    DATA: begin
                                        transfer_address<=pointer; data<=received; writing<=1; pending<=1;
                                        pointer[5:0]<=pointer[5:0]+1'b1;
                                        after_ack<=DATA;
                                    end
                                endcase
                            end
                        end
                    end
                    ACK_FALL: if (fall) begin drive_low<=1; phase<=ACK_RISE; end
                    ACK_RISE: if (rise) phase<=ACK_END;
                    ACK_END: if (fall) begin
                        drive_low<=0; phase<=after_ack;
                        if (after_ack==SEND) fetch(pointer);
                    end
                    SEND: if (rise) begin
                        bit_count<=bit_count+1'b1;
                        if (&bit_count) begin phase<=SEND_END; pointer<=pointer+1'b1; end
                    end else if (fall) drive_low<=!read_byte[7-bit_count];
                    SEND_END: if (fall) begin drive_low<=0; phase<=MASTER_ACK; end
                    MASTER_ACK: if (rise) begin
                        reading<=!master_sda; phase<=MASTER_FALL;
                    end
                    MASTER_FALL: if (fall) begin
                        phase<=reading ? SEND : IDLE;
                        if (reading) fetch(pointer);
                    end
                    default: begin end
                endcase
            end
        end
    end
endmodule
