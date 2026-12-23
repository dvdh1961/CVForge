module primer25k_usb_status (
    input wire clk, reset_n, usb_clk, usb_reset_n,
    input wire pll_lock, bus_idle_device, enumerated, game_report,
    input wire [11:0] pad,
    output wire [3:0] status
);
    reg attached_seen = 0, report_seen = 0;
    reg [3:0] sync1 = 0, sync2 = 0;
    always @(posedge usb_clk)
        if (!usb_reset_n) begin
            attached_seen <= 0;
            report_seen <= 0;
        end else begin
            if (bus_idle_device)
                attached_seen <= 1;
            if (!enumerated)
                report_seen <= 0;
            else if (game_report)
                report_seen <= 1;
        end

    reg button_seen = 0;
    always @(posedge clk)
        if (!reset_n) begin
            sync1 <= 0;
            sync2 <= 0;
            button_seen <= 0;
        end else begin
            sync1 <= {pll_lock, attached_seen, enumerated, report_seen};
            sync2 <= sync1;
            if (!sync2[1])
                button_seen <= 0;
            else if (|pad)
                button_seen <= 1;
        end

    assign status = !sync2[3] ? 4'd0 :
                    sync2[1] ? (button_seen ? 4'd5 : sync2[0] ? 4'd4 : 4'd3) :
                    sync2[2] ? 4'd2 : 4'd1;
endmodule
