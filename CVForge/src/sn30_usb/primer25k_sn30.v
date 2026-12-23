module primer25k_sn30 #(
    parameter USB_ROM = "usb_hid_host_rom_hub_probe.mem"
) (
    input wire clk, reset_n,
    inout wire usb_dp, usb_dm,
    output wire [11:0] pad, pad2,
    output wire page_l2,
    output wire [3:0] usb_status,
    output wire [2:0] usb_stage
);
    wire usb_clk, usb_lock, usb_reset_n;
    wire [1:0] dp_o, dm_o, output_enable;
    wire [11:0] rom_addr;
    wire [7:0] rom_data;
    wire rom_en;
    wire [3:0] active_ports;
    wire [51:0] port_pads;
    wire [12:0] player1, player2;

    Gowin_USB_PLL usb_pll(.clkin(clk), .clkout0(usb_clk), .lock(usb_lock));
    Reset_Sync usb_reset(.clk(usb_clk), .ext_reset(reset_n && usb_lock), .resetn(usb_reset_n));
    assign usb_dp = output_enable[0] ? dp_o[0] : 1'bz;
    assign usb_dm = output_enable[0] ? dm_o[0] : 1'bz;

    // Root-device unplug (hub or directly attached gamepad). Ignore transmitted
    // packets and short EOPs; hub-child hotplug is handled within the host.
    reg [15:0] detach_count = 0;
    always @(posedge usb_clk)
        if (!usb_reset_n || output_enable[0] || usb_dp || usb_dm)
            detach_count <= 0;
        else if (!(&detach_count))
            detach_count <= detach_count + 1'b1;
    wire host_reset = !usb_reset_n || (&detach_count);

    usb_hid_host_rom #(.MEMORY_FILE(USB_ROM)) program_rom (
        .clk(usb_clk), .addr(rom_addr), .dout(rom_data), .en(1'b1)
    );
    ukp #(.PORTS(2), .FULL_SPEED(1)) host (
        .clk(usb_clk), .reset(host_reset),
        .usb_dp_i({1'b0,usb_dp}), .usb_dm_i({1'b0,usb_dm}),
        .usb_dp_o(dp_o), .usb_dm_o(dm_o), .usb_oe(output_enable),
        .load_data(8'd0), .rom_addr(rom_addr), .rom_dout(rom_data), .rom_en(rom_en),
        .debug_stage(usb_stage), .hub_port_debug(usb_status),
        .game_active(active_ports), .game_pads(port_pads)
    );

    primer25k_pad_slots slots(.clk(usb_clk),.reset(host_reset),
        .active(active_ports),.pads(port_pads),.p1(player1),.p2(player2));

    // USB clock -> console clock: control state stays stable between reports.
    (* async_reg = "true" *) reg [12:0] p1_meta = 0, p1_sync = 0;
    (* async_reg = "true" *) reg [12:0] p2_meta = 0, p2_sync = 0;
    always @(posedge clk) begin
        if (!reset_n) begin
            p1_meta <= 0; p1_sync <= 0;
            p2_meta <= 0; p2_sync <= 0;
        end else begin
            p1_meta <= player1; p1_sync <= p1_meta;
            p2_meta <= player2; p2_sync <= p2_meta;
        end
    end
    assign pad = p1_sync[11:0];
    assign pad2 = p2_sync[11:0];
    assign page_l2 = p1_sync[12];
endmodule

// Only the two report layouts known from the original CVForge HID profile
// and the LS-STABLE hardware test. No arbitrary HID descriptor mapping.
module primer25k_pad_decode(
    input wire [55:0] report,
    input wire [7:0] length,
    input wire low_speed,
    output wire [12:0] pad
);
    wire [7:0] buttons = report[47:40];
    wire [7:0] extra = report[55:48];
    wire [3:0] hat = buttons[3:0];
    wire valid = length >= 7 && report[7:0] == 8'h01;
    wire up    = (hat == 0 || hat == 1 || hat == 7) ||
                 (low_speed && hat >= 8 && report[39:38] == 2'b00);
    wire right = (hat == 1 || hat == 2 || hat == 3) ||
                 (low_speed && hat >= 8 && report[31:30] == 2'b11);
    wire down  = (hat == 3 || hat == 4 || hat == 5) ||
                 (low_speed && hat >= 8 && report[39:38] == 2'b11);
    wire left  = (hat == 5 || hat == 6 || hat == 7) ||
                 (low_speed && hat >= 8 && report[31:30] == 2'b00);
    // Exact prior DS4/SN30 mapping for Full-Speed.
    wire a = low_speed ? buttons[5] : buttons[6];
    wire b = low_speed ? buttons[6] : buttons[5];
    wire x = low_speed ? buttons[4] : buttons[7];
    wire y = low_speed ? buttons[7] : buttons[4];
    assign pad = valid ? {extra[2], extra[1:0], y, x, b, a,
                         extra[5], a || b, left, down, right, up} : 13'd0;
endmodule

// Reserve a player slot for its original hub port. Unplugging a controller
// releases its buttons, not the other player's identity. A new port may
// claim an inactive slot. Simultaneous new reports are assigned in port order.
module primer25k_pad_slots(
    input wire clk, reset,
    input wire [3:0] active,
    input wire [51:0] pads,
    output reg [12:0] p1, p2
);
    reg [3:0] owner1 = 0, owner2 = 0;
    wire [3:0] free_ports = active & ~(owner1 | owner2);
    wire [3:0] next_port = free_ports & (~free_ports + 4'd1);
    wire live1 = |(owner1 & active);
    wire live2 = |(owner2 & active);
    always @(posedge clk) begin
        if(reset) begin owner1<=0; owner2<=0; end
        else if (|next_port) begin
            if (owner1==0) owner1<=next_port;
            else if (owner2==0) owner2<=next_port;
            else if (!live1) owner1<=next_port;
            else if (!live2) owner2<=next_port;
        end
    end

    // One-hot AND/OR muxes (no wide dynamic indexing).
    always @* begin
        p1=0; p2=0;
        if(!reset) begin
            p1 = ({13{owner1[0] & active[0]}} & pads[12:0]) |
                 ({13{owner1[1] & active[1]}} & pads[25:13]) |
                 ({13{owner1[2] & active[2]}} & pads[38:26]) |
                 ({13{owner1[3] & active[3]}} & pads[51:39]);
            p2 = ({13{owner2[0] & active[0]}} & pads[12:0]) |
                 ({13{owner2[1] & active[1]}} & pads[25:13]) |
                 ({13{owner2[2] & active[2]}} & pads[38:26]) |
                 ({13{owner2[3] & active[3]}} & pads[51:39]);
        end
    end
endmodule

module primer25k_joy_port (
    input wire opcode_keypad,
    input wire clk, reset_n, io_write,
    input wire [7:0] address,
    input wire [11:0] pad, pad2,
    output wire [7:0] data
);
    reg joystick_mode = 0;
    always @(posedge clk) begin
        if (!reset_n)
            joystick_mode <= 0;
        else if (io_write) begin
            case (address[7:5])
                3'b100: joystick_mode <= 0; // 80h–9Fh
                3'b110: joystick_mode <= 1; // C0h–DFh
                default: ;
            endcase
        end
    end
    // Frogger key matrix: A/B select 1/2 players; X/Y set slow/fast;
    // L/R control music; Start is the ColecoVision asterisk.
    wire [11:0] selected_pad = address[1] ? pad2 : pad;
    wire fire = opcode_keypad ? (selected_pad[6] || selected_pad[5]) : selected_pad[4];
    wire right_fire = opcode_keypad && selected_pad[7];
    wire [7:0] joy_data = {1'b0, !fire, 2'b11, ~selected_pad[3:0]};
    wire [3:0] keypad = selected_pad[5] ? 4'h9 :
                        selected_pad[6] ? 4'hd :
                        selected_pad[7] ? 4'h7 :
                        selected_pad[8] ? 4'hc :
                        selected_pad[9] ? 4'h2 :
                        selected_pad[10] ? (opcode_keypad ? 4'h9 : 4'h3) :
                        selected_pad[11] ? (opcode_keypad ? 4'h6 : 4'he) : 4'hf;
    wire [7:0] key_data = {1'b0, !right_fire, 2'b11, keypad};
    assign data = address[7:5] != 3'b111 ? 8'hff :
                  joystick_mode ? joy_data : key_data;
endmodule
