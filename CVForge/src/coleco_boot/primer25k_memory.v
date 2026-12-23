module primer25k_memory (
    input wire clk, write_ram,
    input wire [15:0] address,
    input wire [7:0] data_in,
    output wire [7:0] data_out
);
    reg [7:0] bios [0:8191] /* synthesis syn_romstyle = "block_rom" */;
    reg [7:0] work_ram [0:1023];
    reg [7:0] bios_data, ram_data;
    initial begin
        $readmemh("src/coleco_boot/bios.mi", bios);

    end

    always @(posedge clk) begin
        bios_data <= bios[address[12:0]];
        if (write_ram)
            work_ram[address[9:0]] <= data_in;
        else
            ram_data <= work_ram[address[9:0]];
    end
    assign data_out = address[15:13] == 3'b000 ? bios_data :
                      address[15:13] == 3'b011 ? ram_data : 8'hff;
endmodule
