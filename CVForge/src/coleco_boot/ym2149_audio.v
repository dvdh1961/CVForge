//
// YM-2149 / AY-3-8910 Complex Sound Generator
// Matthew Hagerty
// June 2020
// https://dnotq.io
//

// Released under the 3-Clause BSD License:
//
// Copyright 2020 Matthew Hagerty (matthew <at> dnotq <dot> io)
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are met:
//
// 1. Redistributions of source code must retain the above copyright notice,
// this list of conditions and the following disclaimer.
//
// 2. Redistributions in binary form must reproduce the above copyright
// notice, this list of conditions and the following disclaimer in the
// documentation and/or other materials provided with the distribution.
//
// 3. Neither the name of the copyright holder nor the names of its
// contributors may be used to endorse or promote products derived from this
// software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
// AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
// IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
// ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
// LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
// CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
// SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
// INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
// CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
// ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
// POSSIBILITY OF SUCH DAMAGE.
// GHDL conversion for Gowin. See LEESMIJ.md.
module ym2149_audio
  (input  clk_i,
   input  en_clk_psg_i,
   input  sel_n_i,
   input  reset_n_i,
   input  bc_i,
   input  bdir_i,
   input  [7:0] data_i,
   input  [7:0] io_a_i,
   input  [7:0] io_b_i,
   output [7:0] data_r_o,
   output [7:0] io_a_o,
   output [7:0] io_b_o,
   output [11:0] ch_a_o,
   output [11:0] ch_b_o,
   output [11:0] ch_c_o,
   output [13:0] mix_audio_o,
   output [13:0] pcm14s_o);
  reg [3:0] reg_addr_r;
  wire [3:0] reg_addr_x;
  reg [7:0] data_i_r;
  reg [7:0] data_o_r;
  reg [1:0] busctl_r;
  reg sel_n_r;
  reg sel_ff_r;
  wire sel_ff_x;
  wire en_int_clk_psg_s;
  reg [127:0] reg_file_ar;
  wire en_data_rd_s;
  wire en_data_wr_s;
  reg [11:0] ch_a_level_r;
  wire [11:0] ch_a_level_x;
  reg [11:0] ch_b_level_r;
  wire [11:0] ch_b_level_x;
  reg [11:0] ch_c_level_r;
  wire [11:0] ch_c_level_x;
  wire [11:0] ch_a_period_s;
  wire ch_a_tone_en_n_s;
  wire ch_a_noise_en_n_s;
  wire ch_a_mode_s;
  wire [11:0] ch_b_period_s;
  wire ch_b_tone_en_n_s;
  wire ch_b_noise_en_n_s;
  wire ch_b_mode_s;
  wire [11:0] ch_c_period_s;
  wire ch_c_tone_en_n_s;
  wire ch_c_noise_en_n_s;
  wire ch_c_mode_s;
  wire [4:0] noise_period_s;
  wire [15:0] env_period_s;
  wire env_continue_s;
  wire env_attack_s;
  wire env_alternate_s;
  wire env_hold_s;
  reg [2:0] clk_div8_r;
  wire [2:0] clk_div8_x;
  reg en_cnt_r;
  wire en_cnt_x;
  reg [11:0] ch_a_cnt_r;
  wire [11:0] ch_a_cnt_x;
  wire flatline_a_s;
  reg tone_a_r;
  wire tone_a_x;
  reg [11:0] ch_b_cnt_r;
  wire [11:0] ch_b_cnt_x;
  wire flatline_b_s;
  reg tone_b_r;
  wire tone_b_x;
  reg [11:0] ch_c_cnt_r;
  wire [11:0] ch_c_cnt_x;
  wire flatline_c_s;
  reg tone_c_r;
  wire tone_c_x;
  reg [4:0] noise_cnt_r;
  wire [4:0] noise_cnt_x;
  wire flatline_n_s;
  reg noise_ff_r;
  wire noise_ff_x;
  reg [16:0] noise_lfsr_r;
  wire [16:0] noise_lfsr_x;
  wire noise_fb_s;
  wire noise_s;
  wire mix_a_s;
  wire mix_b_s;
  wire mix_c_s;
  reg env_shape_wr_r;
  wire env_shape_wr_x;
  wire env_rst_s;
  reg [15:0] env_cnt_r;
  wire [15:0] env_cnt_x;
  reg env_ff_r;
  wire env_ff_x;
  reg [4:0] shape_cnt_r;
  wire [4:0] shape_cnt_x;
  reg continue_ff_r;
  wire continue_ff_x;
  reg attack_ff_r;
  wire attack_ff_x;
  reg hold_ff_r;
  wire hold_ff_x;
  wire env_sel_s;
  wire [4:0] env_out_s;
  wire [11:0] level_a_s;
  wire [11:0] level_b_s;
  wire [11:0] level_c_s;
  reg [11:0] dac_a_r;
  reg [11:0] dac_b_r;
  reg [11:0] dac_c_r;
  reg [13:0] sum_audio_r;
  wire dac_reg_bit0_s;
  wire [11:0] dac_reg_level_s;
  wire [11:0] dac_env_level_s;
  reg [11:0] sign_a_r;
  wire [11:0] sign_a_x;
  wire [11:0] level_a_env_s;
  reg [11:0] sign_b_r;
  wire [11:0] sign_b_x;
  wire [11:0] level_b_env_s;
  reg [11:0] sign_c_r;
  wire [11:0] sign_c_x;
  wire [11:0] level_c_env_s;
  reg [13:0] pcm14s_r;
  wire [1:0] n50_o;
  wire n58_o;
  wire n60_o;
  wire n62_o;
  wire [3:0] n63_o;
  wire n65_o;
  wire [3:0] n66_o;
  wire [3:0] n67_o;
  wire [2:0] n68_o;
  reg [3:0] n69_o;
  reg n72_o;
  reg n76_o;
  wire n80_o;
  wire n81_o;
  wire [3:0] n84_o;
  wire n86_o;
  wire n87_o;
  wire [3:0] n89_o;
  wire [4:0] n90_o;
  wire [4:0] n93_o;
  wire n97_o;
  wire [11:0] n98_o;
  wire n100_o;
  wire [11:0] n101_o;
  wire n103_o;
  wire [11:0] n104_o;
  wire n108_o;
  wire [3:0] n127_o;
  wire [3:0] n132_o;
  wire [127:0] n135_o;
  wire [11:0] n136_o;
  wire [11:0] n137_o;
  wire [11:0] n138_o;
  wire [7:0] n139_o;
  wire [127:0] n140_o;
  wire [11:0] n141_o;
  wire [11:0] n142_o;
  wire [11:0] n143_o;
  wire [3:0] n144_o;
  wire n145_o;
  wire [127:0] n146_o;
  wire [11:0] n147_o;
  wire [11:0] n148_o;
  wire [11:0] n149_o;
  wire n150_o;
  wire [3:0] n152_o;
  wire [7:0] n154_o;
  wire [127:0] n155_o;
  wire [127:0] n156_o;
  wire [11:0] n158_o;
  wire [11:0] n160_o;
  wire [11:0] n162_o;
  wire n164_o;
  wire [3:0] n173_o;
  wire [7:0] n174_o;
  wire [11:0] n175_o;
  wire n176_o;
  wire n177_o;
  wire n178_o;
  wire [3:0] n179_o;
  wire [7:0] n180_o;
  wire [11:0] n181_o;
  wire n182_o;
  wire n183_o;
  wire n184_o;
  wire [3:0] n185_o;
  wire [7:0] n186_o;
  wire [11:0] n187_o;
  wire n188_o;
  wire n189_o;
  wire n190_o;
  wire [4:0] n191_o;
  wire [7:0] n192_o;
  wire [7:0] n193_o;
  wire [15:0] n194_o;
  wire n195_o;
  wire n196_o;
  wire n197_o;
  wire n198_o;
  wire [7:0] n207_o;
  wire [7:0] n208_o;
  wire n209_o;
  wire n210_o;
  wire n211_o;
  wire n212_o;
  wire [2:0] n220_o;
  wire n223_o;
  wire n224_o;
  wire n229_o;
  wire [2:0] n230_o;
  wire n231_o;
  wire [2:0] n233_o;
  wire n235_o;
  wire n240_o;
  wire n241_o;
  wire [11:0] n242_o;
  wire [11:0] n244_o;
  wire [11:0] n245_o;
  wire n248_o;
  wire n249_o;
  wire n252_o;
  wire n253_o;
  wire n254_o;
  wire n255_o;
  wire n256_o;
  wire n258_o;
  wire n259_o;
  wire [11:0] n260_o;
  wire [11:0] n262_o;
  wire [11:0] n263_o;
  wire n266_o;
  wire n267_o;
  wire n270_o;
  wire n271_o;
  wire n272_o;
  wire n273_o;
  wire n274_o;
  wire n276_o;
  wire n277_o;
  wire [11:0] n278_o;
  wire [11:0] n280_o;
  wire [11:0] n281_o;
  wire n284_o;
  wire n285_o;
  wire n288_o;
  wire n289_o;
  wire n290_o;
  wire n291_o;
  wire n292_o;
  wire n296_o;
  wire [11:0] n297_o;
  wire n298_o;
  wire [11:0] n299_o;
  wire n300_o;
  wire [11:0] n301_o;
  wire n302_o;
  wire [11:0] n304_o;
  wire n306_o;
  wire [11:0] n308_o;
  wire n310_o;
  wire [11:0] n312_o;
  wire n314_o;
  wire n323_o;
  wire n324_o;
  wire [4:0] n325_o;
  wire [4:0] n327_o;
  wire [4:0] n328_o;
  wire n331_o;
  wire n332_o;
  wire n335_o;
  wire n336_o;
  wire n337_o;
  wire n338_o;
  wire n339_o;
  wire n340_o;
  wire n341_o;
  wire n342_o;
  wire [15:0] n343_o;
  wire [16:0] n344_o;
  wire n345_o;
  wire n349_o;
  wire n350_o;
  wire n351_o;
  wire [16:0] n352_o;
  wire [4:0] n353_o;
  wire n354_o;
  wire n355_o;
  wire [4:0] n357_o;
  wire n359_o;
  wire [16:0] n361_o;
  wire n366_o;
  wire n367_o;
  wire n368_o;
  wire n369_o;
  wire n370_o;
  wire n371_o;
  wire n372_o;
  wire n373_o;
  wire n374_o;
  wire n376_o;
  wire n377_o;
  wire [15:0] n378_o;
  wire [15:0] n380_o;
  wire [15:0] n381_o;
  wire n382_o;
  wire n383_o;
  wire n384_o;
  wire n385_o;
  wire n386_o;
  wire n387_o;
  wire [4:0] n389_o;
  wire [4:0] n391_o;
  wire n395_o;
  wire n396_o;
  wire n397_o;
  wire [4:0] n398_o;
  wire [15:0] n399_o;
  wire n400_o;
  wire n401_o;
  wire [15:0] n403_o;
  wire n405_o;
  wire [4:0] n407_o;
  wire n413_o;
  wire n414_o;
  wire n415_o;
  wire n416_o;
  wire n417_o;
  wire n419_o;
  wire n420_o;
  wire n421_o;
  wire n423_o;
  wire n424_o;
  wire n426_o;
  wire [4:0] n427_o;
  wire [4:0] n428_o;
  wire n429_o;
  wire [4:0] n430_o;
  wire [4:0] n433_o;
  wire n439_o;
  wire n440_o;
  wire n441_o;
  wire n442_o;
  wire n443_o;
  wire n444_o;
  wire n445_o;
  wire n446_o;
  wire n447_o;
  wire n449_o;
  wire n451_o;
  wire n453_o;
  wire n459_o;
  wire [11:0] n460_o;
  wire n461_o;
  wire [11:0] n462_o;
  wire n464_o;
  wire [11:0] n465_o;
  wire n466_o;
  wire [11:0] n467_o;
  wire n469_o;
  wire [11:0] n470_o;
  wire n471_o;
  wire [11:0] n472_o;
  wire [13:0] n477_o;
  wire [13:0] n479_o;
  wire [13:0] n480_o;
  wire [13:0] n482_o;
  wire [13:0] n483_o;
  wire n493_o;
  wire [11:0] n494_o;
  wire n495_o;
  wire [11:0] n496_o;
  wire n497_o;
  wire [11:0] n498_o;
  wire [11:0] n500_o;
  wire n501_o;
  wire n502_o;
  wire n503_o;
  wire n504_o;
  wire n505_o;
  wire [11:0] n506_o;
  wire [10:0] n507_o;
  wire [10:0] n508_o;
  wire [11:0] n510_o;
  wire [11:0] n512_o;
  wire n513_o;
  wire [11:0] n514_o;
  wire [10:0] n515_o;
  wire [11:0] n517_o;
  wire [11:0] n519_o;
  wire n520_o;
  wire n521_o;
  wire n522_o;
  wire n523_o;
  wire n524_o;
  wire [11:0] n525_o;
  wire [10:0] n526_o;
  wire [10:0] n527_o;
  wire [11:0] n529_o;
  wire [11:0] n531_o;
  wire n532_o;
  wire [11:0] n533_o;
  wire [10:0] n534_o;
  wire [11:0] n536_o;
  wire [11:0] n538_o;
  wire n539_o;
  wire n540_o;
  wire n541_o;
  wire n542_o;
  wire n543_o;
  wire [11:0] n544_o;
  wire [10:0] n545_o;
  wire [10:0] n546_o;
  wire [11:0] n548_o;
  wire [11:0] n550_o;
  wire n551_o;
  wire [11:0] n552_o;
  wire [10:0] n553_o;
  wire [11:0] n555_o;
  wire n559_o;
  wire n560_o;
  wire [1:0] n561_o;
  wire [13:0] n562_o;
  wire n563_o;
  wire n564_o;
  wire [1:0] n565_o;
  wire [13:0] n566_o;
  wire [13:0] n567_o;
  wire n568_o;
  wire n569_o;
  wire [1:0] n570_o;
  wire [13:0] n571_o;
  wire [13:0] n572_o;
  reg [3:0] n582_q;
  reg [7:0] n583_q;
  reg [7:0] n584_q;
  reg [1:0] n585_q;
  reg n586_q;
  wire n587_o;
  reg n588_q;
  reg [127:0] n589_q;
  reg [11:0] n590_q;
  reg [11:0] n591_q;
  reg [11:0] n592_q;
  reg [2:0] n593_q;
  reg n594_q;
  reg [11:0] n595_q;
  reg n596_q;
  reg [11:0] n597_q;
  reg n598_q;
  reg [11:0] n599_q;
  reg n600_q;
  reg [4:0] n601_q;
  reg n602_q;
  reg [16:0] n603_q;
  reg n604_q;
  reg [15:0] n605_q;
  reg n606_q;
  reg [4:0] n607_q;
  reg n608_q;
  reg n609_q;
  reg n610_q;
  wire [11:0] n611_o;
  reg [11:0] n612_q;
  wire [11:0] n613_o;
  reg [11:0] n614_q;
  wire [11:0] n615_o;
  reg [11:0] n616_q;
  wire [13:0] n617_o;
  reg [13:0] n618_q;
  wire [11:0] n619_o;
  reg [11:0] n620_q;
  wire [11:0] n621_o;
  reg [11:0] n622_q;
  wire [11:0] n623_o;
  reg [11:0] n624_q;
  wire [13:0] n625_o;
  reg [13:0] n626_q;
  wire [11:0] n628_data; // mem_rd
  wire [11:0] n629_data; // mem_rd
  wire [7:0] n630_o;
  wire [7:0] n631_o;
  wire [7:0] n632_o;
  wire [7:0] n633_o;
  wire [7:0] n634_o;
  wire [7:0] n635_o;
  wire [7:0] n636_o;
  wire [7:0] n637_o;
  wire [7:0] n638_o;
  wire [7:0] n639_o;
  wire [7:0] n640_o;
  wire [7:0] n641_o;
  wire [7:0] n642_o;
  wire [7:0] n643_o;
  wire [7:0] n644_o;
  wire [7:0] n645_o;
  wire [1:0] n646_o;
  reg [7:0] n647_o;
  wire [1:0] n648_o;
  reg [7:0] n649_o;
  wire [1:0] n650_o;
  reg [7:0] n651_o;
  wire [1:0] n652_o;
  reg [7:0] n653_o;
  wire [1:0] n654_o;
  reg [7:0] n655_o;
  wire n656_o;
  wire n657_o;
  wire n658_o;
  wire n659_o;
  wire n660_o;
  wire n661_o;
  wire n662_o;
  wire n663_o;
  wire n664_o;
  wire n665_o;
  wire n666_o;
  wire n667_o;
  wire n668_o;
  wire n669_o;
  wire n670_o;
  wire n671_o;
  wire n672_o;
  wire n673_o;
  wire n674_o;
  wire n675_o;
  wire n676_o;
  wire n677_o;
  wire n678_o;
  wire n679_o;
  wire n680_o;
  wire n681_o;
  wire n682_o;
  wire n683_o;
  wire n684_o;
  wire n685_o;
  wire n686_o;
  wire n687_o;
  wire n688_o;
  wire n689_o;
  wire n690_o;
  wire n691_o;
  wire [7:0] n692_o;
  wire [7:0] n693_o;
  wire [7:0] n694_o;
  wire [7:0] n695_o;
  wire [7:0] n696_o;
  wire [7:0] n697_o;
  wire [7:0] n698_o;
  wire [7:0] n699_o;
  wire [7:0] n700_o;
  wire [7:0] n701_o;
  wire [7:0] n702_o;
  wire [7:0] n703_o;
  wire [7:0] n704_o;
  wire [7:0] n705_o;
  wire [7:0] n706_o;
  wire [7:0] n707_o;
  wire [7:0] n708_o;
  wire [7:0] n709_o;
  wire [7:0] n710_o;
  wire [7:0] n711_o;
  wire [7:0] n712_o;
  wire [7:0] n713_o;
  wire [7:0] n714_o;
  wire [7:0] n715_o;
  wire [7:0] n716_o;
  wire [7:0] n717_o;
  wire [7:0] n718_o;
  wire [7:0] n719_o;
  wire [7:0] n720_o;
  wire [7:0] n721_o;
  wire [7:0] n722_o;
  wire [7:0] n723_o;
  wire [127:0] n724_o;
  assign data_r_o = data_o_r; //(module output)
  assign io_a_o = n207_o; //(module output)
  assign io_b_o = n208_o; //(module output)
  assign ch_a_o = dac_a_r; //(module output)
  assign ch_b_o = dac_b_r; //(module output)
  assign ch_c_o = dac_c_r; //(module output)
  assign mix_audio_o = sum_audio_r; //(module output)
  assign pcm14s_o = pcm14s_r; //(module output)
  /* ym2149_audio.vhd:183:11  */
  always @*
    reg_addr_r = n582_q; // (isignal)
  initial
    reg_addr_r = 4'b0000;
  /* ym2149_audio.vhd:184:11  */
  assign reg_addr_x = n69_o; // (signal)
  /* ym2149_audio.vhd:185:11  */
  always @*
    data_i_r = n583_q; // (isignal)
  initial
    data_i_r = 8'b00000000;
  /* ym2149_audio.vhd:186:11  */
  always @*
    data_o_r = n584_q; // (isignal)
  initial
    data_o_r = 8'b00000000;
  /* ym2149_audio.vhd:187:11  */
  always @*
    busctl_r = n585_q; // (isignal)
  initial
    busctl_r = 2'b00;
  /* ym2149_audio.vhd:188:11  */
  always @*
    sel_n_r = n586_q; // (isignal)
  initial
    sel_n_r = 1'b1;
  /* ym2149_audio.vhd:189:11  */
  always @*
    sel_ff_r = n588_q; // (isignal)
  initial
    sel_ff_r = 1'b1;
  /* ym2149_audio.vhd:190:11  */
  assign sel_ff_x = n209_o; // (signal)
  /* ym2149_audio.vhd:191:11  */
  assign en_int_clk_psg_s = n212_o; // (signal)
  /* ym2149_audio.vhd:195:11  */
  always @*
    reg_file_ar = n589_q; // (isignal)
  initial
    reg_file_ar = 128'b00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000;
  /* ym2149_audio.vhd:197:11  */
  assign en_data_rd_s = n72_o; // (signal)
  /* ym2149_audio.vhd:198:11  */
  assign en_data_wr_s = n76_o; // (signal)
  /* ym2149_audio.vhd:201:11  */
  always @*
    ch_a_level_r = n590_q; // (isignal)
  initial
    ch_a_level_r = 12'b000000000000;
  /* ym2149_audio.vhd:202:11  */
  assign ch_a_level_x = n98_o; // (signal)
  /* ym2149_audio.vhd:203:11  */
  always @*
    ch_b_level_r = n591_q; // (isignal)
  initial
    ch_b_level_r = 12'b000000000000;
  /* ym2149_audio.vhd:204:11  */
  assign ch_b_level_x = n101_o; // (signal)
  /* ym2149_audio.vhd:205:11  */
  always @*
    ch_c_level_r = n592_q; // (isignal)
  initial
    ch_c_level_r = 12'b000000000000;
  /* ym2149_audio.vhd:206:11  */
  assign ch_c_level_x = n104_o; // (signal)
  /* ym2149_audio.vhd:209:11  */
  assign ch_a_period_s = n175_o; // (signal)
  /* ym2149_audio.vhd:210:11  */
  assign ch_a_tone_en_n_s = n176_o; // (signal)
  /* ym2149_audio.vhd:211:11  */
  assign ch_a_noise_en_n_s = n177_o; // (signal)
  /* ym2149_audio.vhd:212:11  */
  assign ch_a_mode_s = n178_o; // (signal)
  /* ym2149_audio.vhd:214:11  */
  assign ch_b_period_s = n181_o; // (signal)
  /* ym2149_audio.vhd:215:11  */
  assign ch_b_tone_en_n_s = n182_o; // (signal)
  /* ym2149_audio.vhd:216:11  */
  assign ch_b_noise_en_n_s = n183_o; // (signal)
  /* ym2149_audio.vhd:217:11  */
  assign ch_b_mode_s = n184_o; // (signal)
  /* ym2149_audio.vhd:219:11  */
  assign ch_c_period_s = n187_o; // (signal)
  /* ym2149_audio.vhd:220:11  */
  assign ch_c_tone_en_n_s = n188_o; // (signal)
  /* ym2149_audio.vhd:221:11  */
  assign ch_c_noise_en_n_s = n189_o; // (signal)
  /* ym2149_audio.vhd:222:11  */
  assign ch_c_mode_s = n190_o; // (signal)
  /* ym2149_audio.vhd:224:11  */
  assign noise_period_s = n191_o; // (signal)
  /* ym2149_audio.vhd:226:11  */
  assign env_period_s = n194_o; // (signal)
  /* ym2149_audio.vhd:227:11  */
  assign env_continue_s = n195_o; // (signal)
  /* ym2149_audio.vhd:228:11  */
  assign env_attack_s = n196_o; // (signal)
  /* ym2149_audio.vhd:229:11  */
  assign env_alternate_s = n197_o; // (signal)
  /* ym2149_audio.vhd:230:11  */
  assign env_hold_s = n198_o; // (signal)
  /* ym2149_audio.vhd:233:11  */
  always @*
    clk_div8_r = n593_q; // (isignal)
  initial
    clk_div8_r = 3'b000;
  /* ym2149_audio.vhd:234:11  */
  assign clk_div8_x = n220_o; // (signal)
  /* ym2149_audio.vhd:235:11  */
  always @*
    en_cnt_r = n594_q; // (isignal)
  initial
    en_cnt_r = 1'b0;
  /* ym2149_audio.vhd:236:11  */
  assign en_cnt_x = n224_o; // (signal)
  /* ym2149_audio.vhd:239:11  */
  always @*
    ch_a_cnt_r = n595_q; // (isignal)
  initial
    ch_a_cnt_r = 12'b000000000000;
  /* ym2149_audio.vhd:240:11  */
  assign ch_a_cnt_x = n242_o; // (signal)
  /* ym2149_audio.vhd:241:11  */
  assign flatline_a_s = n249_o; // (signal)
  /* ym2149_audio.vhd:242:11  */
  always @*
    tone_a_r = n596_q; // (isignal)
  initial
    tone_a_r = 1'b1;
  /* ym2149_audio.vhd:243:11  */
  assign tone_a_x = n252_o; // (signal)
  /* ym2149_audio.vhd:245:11  */
  always @*
    ch_b_cnt_r = n597_q; // (isignal)
  initial
    ch_b_cnt_r = 12'b000000000000;
  /* ym2149_audio.vhd:246:11  */
  assign ch_b_cnt_x = n260_o; // (signal)
  /* ym2149_audio.vhd:247:11  */
  assign flatline_b_s = n267_o; // (signal)
  /* ym2149_audio.vhd:248:11  */
  always @*
    tone_b_r = n598_q; // (isignal)
  initial
    tone_b_r = 1'b1;
  /* ym2149_audio.vhd:249:11  */
  assign tone_b_x = n270_o; // (signal)
  /* ym2149_audio.vhd:251:11  */
  always @*
    ch_c_cnt_r = n599_q; // (isignal)
  initial
    ch_c_cnt_r = 12'b000000000000;
  /* ym2149_audio.vhd:252:11  */
  assign ch_c_cnt_x = n278_o; // (signal)
  /* ym2149_audio.vhd:253:11  */
  assign flatline_c_s = n285_o; // (signal)
  /* ym2149_audio.vhd:254:11  */
  always @*
    tone_c_r = n600_q; // (isignal)
  initial
    tone_c_r = 1'b1;
  /* ym2149_audio.vhd:255:11  */
  assign tone_c_x = n288_o; // (signal)
  /* ym2149_audio.vhd:257:11  */
  always @*
    noise_cnt_r = n601_q; // (isignal)
  initial
    noise_cnt_r = 5'b00000;
  /* ym2149_audio.vhd:258:11  */
  assign noise_cnt_x = n325_o; // (signal)
  /* ym2149_audio.vhd:259:11  */
  assign flatline_n_s = n332_o; // (signal)
  /* ym2149_audio.vhd:260:11  */
  always @*
    noise_ff_r = n602_q; // (isignal)
  initial
    noise_ff_r = 1'b1;
  /* ym2149_audio.vhd:261:11  */
  assign noise_ff_x = n335_o; // (signal)
  /* ym2149_audio.vhd:264:11  */
  always @*
    noise_lfsr_r = n603_q; // (isignal)
  initial
    noise_lfsr_r = 17'b10000000000000000;
  /* ym2149_audio.vhd:265:11  */
  assign noise_lfsr_x = n344_o; // (signal)
  /* ym2149_audio.vhd:266:11  */
  assign noise_fb_s = n342_o; // (signal)
  /* ym2149_audio.vhd:267:11  */
  assign noise_s = n345_o; // (signal)
  /* ym2149_audio.vhd:270:11  */
  assign mix_a_s = n368_o; // (signal)
  /* ym2149_audio.vhd:271:11  */
  assign mix_b_s = n371_o; // (signal)
  /* ym2149_audio.vhd:272:11  */
  assign mix_c_s = n374_o; // (signal)
  /* ym2149_audio.vhd:275:11  */
  always @*
    env_shape_wr_r = n604_q; // (isignal)
  initial
    env_shape_wr_r = 1'b0;
  /* ym2149_audio.vhd:276:11  */
  assign env_shape_wr_x = n81_o; // (signal)
  /* ym2149_audio.vhd:277:11  */
  assign env_rst_s = n387_o; // (signal)
  /* ym2149_audio.vhd:278:11  */
  always @*
    env_cnt_r = n605_q; // (isignal)
  initial
    env_cnt_r = 16'b0000000000000000;
  /* ym2149_audio.vhd:279:11  */
  assign env_cnt_x = n378_o; // (signal)
  /* ym2149_audio.vhd:280:11  */
  always @*
    env_ff_r = n606_q; // (isignal)
  initial
    env_ff_r = 1'b1;
  /* ym2149_audio.vhd:281:11  */
  assign env_ff_x = n385_o; // (signal)
  /* ym2149_audio.vhd:283:11  */
  always @*
    shape_cnt_r = n607_q; // (isignal)
  initial
    shape_cnt_r = 5'b00000;
  /* ym2149_audio.vhd:284:11  */
  assign shape_cnt_x = n389_o; // (signal)
  /* ym2149_audio.vhd:286:11  */
  always @*
    continue_ff_r = n608_q; // (isignal)
  initial
    continue_ff_r = 1'b1;
  /* ym2149_audio.vhd:287:11  */
  assign continue_ff_x = n414_o; // (signal)
  /* ym2149_audio.vhd:288:11  */
  always @*
    attack_ff_r = n609_q; // (isignal)
  initial
    attack_ff_r = 1'b0;
  /* ym2149_audio.vhd:289:11  */
  assign attack_ff_x = n421_o; // (signal)
  /* ym2149_audio.vhd:290:11  */
  always @*
    hold_ff_r = n610_q; // (isignal)
  initial
    hold_ff_r = 1'b0;
  /* ym2149_audio.vhd:291:11  */
  assign hold_ff_x = n424_o; // (signal)
  /* ym2149_audio.vhd:293:11  */
  assign env_sel_s = n416_o; // (signal)
  /* ym2149_audio.vhd:294:11  */
  assign env_out_s = n427_o; // (signal)
  /* ym2149_audio.vhd:297:11  */
  assign level_a_s = n460_o; // (signal)
  /* ym2149_audio.vhd:298:11  */
  assign level_b_s = n465_o; // (signal)
  /* ym2149_audio.vhd:299:11  */
  assign level_c_s = n470_o; // (signal)
  /* ym2149_audio.vhd:302:11  */
  always @*
    dac_a_r = n612_q; // (isignal)
  initial
    dac_a_r = 12'b000000000000;
  /* ym2149_audio.vhd:303:11  */
  always @*
    dac_b_r = n614_q; // (isignal)
  initial
    dac_b_r = 12'b000000000000;
  /* ym2149_audio.vhd:304:11  */
  always @*
    dac_c_r = n616_q; // (isignal)
  initial
    dac_c_r = 12'b000000000000;
  /* ym2149_audio.vhd:305:11  */
  always @*
    sum_audio_r = n618_q; // (isignal)
  initial
    sum_audio_r = 14'b00000000000000;
  /* ym2149_audio.vhd:352:11  */
  assign dac_reg_bit0_s = n87_o; // (signal)
  /* ym2149_audio.vhd:353:11  */
  assign dac_reg_level_s = n629_data; // (signal)
  /* ym2149_audio.vhd:354:11  */
  assign dac_env_level_s = n628_data; // (signal)
  always @*
    sign_a_r = n620_q; // (isignal)
  initial
    sign_a_r = 12'b000000000000;
  /* ym2149_audio.vhd:370:11  */
  assign sign_a_x = n506_o; // (signal)
  /* ym2149_audio.vhd:371:11  */
  assign level_a_env_s = n494_o; // (signal)
  /* ym2149_audio.vhd:372:11  */
  always @*
    sign_b_r = n622_q; // (isignal)
  initial
    sign_b_r = 12'b000000000000;
  /* ym2149_audio.vhd:373:11  */
  assign sign_b_x = n525_o; // (signal)
  /* ym2149_audio.vhd:374:11  */
  assign level_b_env_s = n496_o; // (signal)
  /* ym2149_audio.vhd:375:11  */
  always @*
    sign_c_r = n624_q; // (isignal)
  initial
    sign_c_r = 12'b000000000000;
  /* ym2149_audio.vhd:376:11  */
  assign sign_c_x = n544_o; // (signal)
  /* ym2149_audio.vhd:377:11  */
  assign level_c_env_s = n498_o; // (signal)
  /* ym2149_audio.vhd:379:11  */
  always @*
    pcm14s_r = n626_q; // (isignal)
  initial
    pcm14s_r = 14'b00000000000000;
  /* ym2149_audio.vhd:389:26  */
  assign n50_o = {bdir_i, bc_i};
  /* ym2149_audio.vhd:422:7  */
  assign n58_o = busctl_r == 2'b00;
  /* ym2149_audio.vhd:424:7  */
  assign n60_o = busctl_r == 2'b01;
  /* ym2149_audio.vhd:426:7  */
  assign n62_o = busctl_r == 2'b10;
  /* ym2149_audio.vhd:432:21  */
  assign n63_o = data_i_r[7:4]; // extract
  /* ym2149_audio.vhd:432:34  */
  assign n65_o = n63_o == 4'b0000;
  /* ym2149_audio.vhd:433:44  */
  assign n66_o = data_i_r[3:0]; // extract
  /* ym2149_audio.vhd:432:10  */
  assign n67_o = n65_o ? n66_o : reg_addr_r;
  assign n68_o = {n62_o, n60_o, n58_o};
  /* ym2149_audio.vhd:421:7  */
  always @*
    case (n68_o)
      3'b100: n69_o = reg_addr_r;
      3'b010: n69_o = reg_addr_r;
      3'b001: n69_o = reg_addr_r;
      default: n69_o = n67_o;
    endcase
  /* ym2149_audio.vhd:421:7  */
  always @*
    case (n68_o)
      3'b100: n72_o = 1'b0;
      3'b010: n72_o = 1'b1;
      3'b001: n72_o = 1'b0;
      default: n72_o = 1'b0;
    endcase
  /* ym2149_audio.vhd:421:7  */
  always @*
    case (n68_o)
      3'b100: n76_o = 1'b1;
      3'b010: n76_o = 1'b0;
      3'b001: n76_o = 1'b0;
      default: n76_o = 1'b0;
    endcase
  /* ym2149_audio.vhd:442:51  */
  assign n80_o = reg_addr_r == 4'b1101;
  /* ym2149_audio.vhd:442:35  */
  assign n81_o = n80_o ? en_data_wr_s : 1'b0;
  /* ym2149_audio.vhd:448:40  */
  assign n84_o = data_i_r[3:0]; // extract
  /* ym2149_audio.vhd:448:53  */
  assign n86_o = n84_o == 4'b0000;
  /* ym2149_audio.vhd:448:27  */
  assign n87_o = n86_o ? 1'b0 : 1'b1;
  /* ym2149_audio.vhd:449:61  */
  assign n89_o = data_i_r[3:0]; // extract
  /* ym2149_audio.vhd:449:74  */
  assign n90_o = {n89_o, dac_reg_bit0_s};
  /* ym2149_audio.vhd:449:33  */
  assign n93_o = 5'b11111 - n90_o;
  /* ym2149_audio.vhd:451:52  */
  assign n97_o = reg_addr_r == 4'b1000;
  /* ym2149_audio.vhd:451:36  */
  assign n98_o = n97_o ? dac_reg_level_s : ch_a_level_r;
  /* ym2149_audio.vhd:452:52  */
  assign n100_o = reg_addr_r == 4'b1001;
  /* ym2149_audio.vhd:452:36  */
  assign n101_o = n100_o ? dac_reg_level_s : ch_b_level_r;
  /* ym2149_audio.vhd:453:52  */
  assign n103_o = reg_addr_r == 4'b1010;
  /* ym2149_audio.vhd:453:36  */
  assign n104_o = n103_o ? dac_reg_level_s : ch_c_level_r;
  /* ym2149_audio.vhd:493:20  */
  assign n108_o = ~reset_n_i;
  /* ym2149_audio.vhd:526:37  */
  assign n127_o = 4'b1111 - reg_addr_r;
  /* ym2149_audio.vhd:528:25  */
  assign n132_o = 4'b1111 - reg_addr_r;
  /* ym2149_audio.vhd:527:10  */
  assign n135_o = en_data_wr_s ? n724_o : reg_file_ar;
  /* ym2149_audio.vhd:527:10  */
  assign n136_o = en_data_wr_s ? ch_a_level_x : ch_a_level_r;
  /* ym2149_audio.vhd:527:10  */
  assign n137_o = en_data_wr_s ? ch_b_level_x : ch_b_level_r;
  /* ym2149_audio.vhd:527:10  */
  assign n138_o = en_data_wr_s ? ch_c_level_x : ch_c_level_r;
  /* ym2149_audio.vhd:520:7  */
  assign n139_o = n145_o ? n655_o : data_o_r;
  /* ym2149_audio.vhd:525:10  */
  assign n140_o = en_data_rd_s ? reg_file_ar : n135_o;
  /* ym2149_audio.vhd:525:10  */
  assign n141_o = en_data_rd_s ? ch_a_level_r : n136_o;
  /* ym2149_audio.vhd:525:10  */
  assign n142_o = en_data_rd_s ? ch_b_level_r : n137_o;
  /* ym2149_audio.vhd:525:10  */
  assign n143_o = en_data_rd_s ? ch_c_level_r : n138_o;
  /* ym2149_audio.vhd:520:7  */
  assign n144_o = en_clk_psg_i ? reg_addr_x : reg_addr_r;
  /* ym2149_audio.vhd:520:7  */
  assign n145_o = en_data_rd_s & en_clk_psg_i;
  /* ym2149_audio.vhd:520:7  */
  assign n146_o = en_clk_psg_i ? n140_o : reg_file_ar;
  /* ym2149_audio.vhd:520:7  */
  assign n147_o = en_clk_psg_i ? n141_o : ch_a_level_r;
  /* ym2149_audio.vhd:520:7  */
  assign n148_o = en_clk_psg_i ? n142_o : ch_b_level_r;
  /* ym2149_audio.vhd:520:7  */
  assign n149_o = en_clk_psg_i ? n143_o : ch_c_level_r;
  /* ym2149_audio.vhd:520:7  */
  assign n150_o = en_clk_psg_i ? env_shape_wr_x : env_shape_wr_r;
  /* ym2149_audio.vhd:493:7  */
  assign n152_o = n108_o ? 4'b0000 : n144_o;
  /* ym2149_audio.vhd:493:7  */
  assign n154_o = n108_o ? 8'b00000000 : n139_o;
  assign n155_o = {8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000, 8'b00000000};
  /* ym2149_audio.vhd:493:7  */
  assign n156_o = n108_o ? n155_o : n146_o;
  /* ym2149_audio.vhd:493:7  */
  assign n158_o = n108_o ? 12'b100000000000 : n147_o;
  /* ym2149_audio.vhd:493:7  */
  assign n160_o = n108_o ? 12'b100000000000 : n148_o;
  /* ym2149_audio.vhd:493:7  */
  assign n162_o = n108_o ? 12'b100000000000 : n149_o;
  /* ym2149_audio.vhd:493:7  */
  assign n164_o = n108_o ? 1'b0 : n150_o;
  /* ym2149_audio.vhd:542:48  */
  assign n173_o = reg_file_ar[115:112]; // extract
  /* ym2149_audio.vhd:542:84  */
  assign n174_o = reg_file_ar[127:120]; // extract
  /* ym2149_audio.vhd:542:62  */
  assign n175_o = {n173_o, n174_o};
  /* ym2149_audio.vhd:543:39  */
  assign n176_o = reg_file_ar[64]; // extract
  /* ym2149_audio.vhd:544:39  */
  assign n177_o = reg_file_ar[67]; // extract
  /* ym2149_audio.vhd:545:39  */
  assign n178_o = reg_file_ar[60]; // extract
  /* ym2149_audio.vhd:547:48  */
  assign n179_o = reg_file_ar[99:96]; // extract
  /* ym2149_audio.vhd:547:84  */
  assign n180_o = reg_file_ar[111:104]; // extract
  /* ym2149_audio.vhd:547:62  */
  assign n181_o = {n179_o, n180_o};
  /* ym2149_audio.vhd:548:39  */
  assign n182_o = reg_file_ar[65]; // extract
  /* ym2149_audio.vhd:549:39  */
  assign n183_o = reg_file_ar[68]; // extract
  /* ym2149_audio.vhd:550:39  */
  assign n184_o = reg_file_ar[52]; // extract
  /* ym2149_audio.vhd:552:48  */
  assign n185_o = reg_file_ar[83:80]; // extract
  /* ym2149_audio.vhd:552:84  */
  assign n186_o = reg_file_ar[95:88]; // extract
  /* ym2149_audio.vhd:552:62  */
  assign n187_o = {n185_o, n186_o};
  /* ym2149_audio.vhd:553:39  */
  assign n188_o = reg_file_ar[66]; // extract
  /* ym2149_audio.vhd:554:39  */
  assign n189_o = reg_file_ar[69]; // extract
  /* ym2149_audio.vhd:555:40  */
  assign n190_o = reg_file_ar[44]; // extract
  /* ym2149_audio.vhd:557:48  */
  assign n191_o = reg_file_ar[76:72]; // extract
  /* ym2149_audio.vhd:559:45  */
  assign n192_o = reg_file_ar[31:24]; // extract
  /* ym2149_audio.vhd:559:73  */
  assign n193_o = reg_file_ar[39:32]; // extract
  /* ym2149_audio.vhd:559:51  */
  assign n194_o = {n192_o, n193_o};
  /* ym2149_audio.vhd:560:40  */
  assign n195_o = reg_file_ar[19]; // extract
  /* ym2149_audio.vhd:561:40  */
  assign n196_o = reg_file_ar[18]; // extract
  /* ym2149_audio.vhd:562:40  */
  assign n197_o = reg_file_ar[17]; // extract
  /* ym2149_audio.vhd:563:40  */
  assign n198_o = reg_file_ar[16]; // extract
  /* ym2149_audio.vhd:570:41  */
  assign n207_o = reg_file_ar[15:8]; // extract
  /* ym2149_audio.vhd:571:36  */
  assign n208_o = reg_file_ar[7:0]; // extract
  /* ym2149_audio.vhd:579:16  */
  assign n209_o = ~sel_ff_r;
  /* ym2149_audio.vhd:582:37  */
  assign n210_o = en_clk_psg_i & sel_ff_r;
  /* ym2149_audio.vhd:582:63  */
  assign n211_o = ~sel_n_r;
  /* ym2149_audio.vhd:582:50  */
  assign n212_o = n211_o ? n210_o : en_clk_psg_i;
  /* ym2149_audio.vhd:594:29  */
  assign n220_o = clk_div8_r + 3'b001;
  /* ym2149_audio.vhd:598:36  */
  assign n223_o = clk_div8_r == 3'b011;
  /* ym2149_audio.vhd:598:20  */
  assign n224_o = n223_o ? 1'b1 : 1'b0;
  /* ym2149_audio.vhd:604:20  */
  assign n229_o = ~reset_n_i;
  /* ym2149_audio.vhd:607:7  */
  assign n230_o = en_int_clk_psg_s ? clk_div8_x : clk_div8_r;
  /* ym2149_audio.vhd:607:7  */
  assign n231_o = en_int_clk_psg_s ? en_cnt_x : en_cnt_r;
  /* ym2149_audio.vhd:604:7  */
  assign n233_o = n229_o ? 3'b000 : n230_o;
  /* ym2149_audio.vhd:604:7  */
  assign n235_o = n229_o ? 1'b0 : n231_o;
  /* ym2149_audio.vhd:732:59  */
  assign n240_o = $unsigned(ch_a_cnt_r) >= $unsigned(ch_a_period_s);
  /* ym2149_audio.vhd:732:44  */
  assign n241_o = n240_o & en_cnt_x;
  /* ym2149_audio.vhd:732:23  */
  assign n242_o = n241_o ? 12'b000000000000 : n245_o;
  /* ym2149_audio.vhd:734:18  */
  assign n244_o = ch_a_cnt_r + 12'b000000000001;
  /* ym2149_audio.vhd:732:77  */
  assign n245_o = en_cnt_r ? n244_o : ch_a_cnt_r;
  /* ym2149_audio.vhd:737:43  */
  assign n248_o = $unsigned(ch_a_period_s) < $unsigned(12'b000000000110);
  /* ym2149_audio.vhd:737:24  */
  assign n249_o = n248_o ? 1'b1 : 1'b0;
  /* ym2149_audio.vhd:741:11  */
  assign n252_o = flatline_a_s ? 1'b1 : n256_o;
  /* ym2149_audio.vhd:743:7  */
  assign n253_o = ~tone_a_r;
  /* ym2149_audio.vhd:743:56  */
  assign n254_o = $unsigned(ch_a_cnt_r) >= $unsigned(ch_a_period_s);
  /* ym2149_audio.vhd:743:41  */
  assign n255_o = n254_o & en_cnt_x;
  /* ym2149_audio.vhd:741:35  */
  assign n256_o = n255_o ? n253_o : tone_a_r;
  /* ym2149_audio.vhd:748:59  */
  assign n258_o = $unsigned(ch_b_cnt_r) >= $unsigned(ch_b_period_s);
  /* ym2149_audio.vhd:748:44  */
  assign n259_o = n258_o & en_cnt_x;
  /* ym2149_audio.vhd:748:23  */
  assign n260_o = n259_o ? 12'b000000000000 : n263_o;
  /* ym2149_audio.vhd:749:18  */
  assign n262_o = ch_b_cnt_r + 12'b000000000001;
  /* ym2149_audio.vhd:748:77  */
  assign n263_o = en_cnt_r ? n262_o : ch_b_cnt_r;
  /* ym2149_audio.vhd:752:43  */
  assign n266_o = $unsigned(ch_b_period_s) < $unsigned(12'b000000000110);
  /* ym2149_audio.vhd:752:24  */
  assign n267_o = n266_o ? 1'b1 : 1'b0;
  /* ym2149_audio.vhd:755:11  */
  assign n270_o = flatline_b_s ? 1'b1 : n274_o;
  /* ym2149_audio.vhd:756:7  */
  assign n271_o = ~tone_b_r;
  /* ym2149_audio.vhd:756:56  */
  assign n272_o = $unsigned(ch_b_cnt_r) >= $unsigned(ch_b_period_s);
  /* ym2149_audio.vhd:756:41  */
  assign n273_o = n272_o & en_cnt_x;
  /* ym2149_audio.vhd:755:35  */
  assign n274_o = n273_o ? n271_o : tone_b_r;
  /* ym2149_audio.vhd:761:59  */
  assign n276_o = $unsigned(ch_c_cnt_r) >= $unsigned(ch_c_period_s);
  /* ym2149_audio.vhd:761:44  */
  assign n277_o = n276_o & en_cnt_x;
  /* ym2149_audio.vhd:761:23  */
  assign n278_o = n277_o ? 12'b000000000000 : n281_o;
  /* ym2149_audio.vhd:762:18  */
  assign n280_o = ch_c_cnt_r + 12'b000000000001;
  /* ym2149_audio.vhd:761:77  */
  assign n281_o = en_cnt_r ? n280_o : ch_c_cnt_r;
  /* ym2149_audio.vhd:765:43  */
  assign n284_o = $unsigned(ch_c_period_s) < $unsigned(12'b000000000110);
  /* ym2149_audio.vhd:765:24  */
  assign n285_o = n284_o ? 1'b1 : 1'b0;
  /* ym2149_audio.vhd:768:11  */
  assign n288_o = flatline_c_s ? 1'b1 : n292_o;
  /* ym2149_audio.vhd:769:7  */
  assign n289_o = ~tone_c_r;
  /* ym2149_audio.vhd:769:56  */
  assign n290_o = $unsigned(ch_c_cnt_r) >= $unsigned(ch_c_period_s);
  /* ym2149_audio.vhd:769:41  */
  assign n291_o = n290_o & en_cnt_x;
  /* ym2149_audio.vhd:768:35  */
  assign n292_o = n291_o ? n289_o : tone_c_r;
  /* ym2149_audio.vhd:778:20  */
  assign n296_o = ~reset_n_i;
  /* ym2149_audio.vhd:788:7  */
  assign n297_o = en_int_clk_psg_s ? ch_a_cnt_x : ch_a_cnt_r;
  /* ym2149_audio.vhd:788:7  */
  assign n298_o = en_int_clk_psg_s ? tone_a_x : tone_a_r;
  /* ym2149_audio.vhd:788:7  */
  assign n299_o = en_int_clk_psg_s ? ch_b_cnt_x : ch_b_cnt_r;
  /* ym2149_audio.vhd:788:7  */
  assign n300_o = en_int_clk_psg_s ? tone_b_x : tone_b_r;
  /* ym2149_audio.vhd:788:7  */
  assign n301_o = en_int_clk_psg_s ? ch_c_cnt_x : ch_c_cnt_r;
  /* ym2149_audio.vhd:788:7  */
  assign n302_o = en_int_clk_psg_s ? tone_c_x : tone_c_r;
  /* ym2149_audio.vhd:778:7  */
  assign n304_o = n296_o ? 12'b000000000000 : n297_o;
  /* ym2149_audio.vhd:778:7  */
  assign n306_o = n296_o ? 1'b1 : n298_o;
  /* ym2149_audio.vhd:778:7  */
  assign n308_o = n296_o ? 12'b000000000000 : n299_o;
  /* ym2149_audio.vhd:778:7  */
  assign n310_o = n296_o ? 1'b1 : n300_o;
  /* ym2149_audio.vhd:778:7  */
  assign n312_o = n296_o ? 12'b000000000000 : n301_o;
  /* ym2149_audio.vhd:778:7  */
  assign n314_o = n296_o ? 1'b1 : n302_o;
  /* ym2149_audio.vhd:833:60  */
  assign n323_o = $unsigned(noise_cnt_r) >= $unsigned(noise_period_s);
  /* ym2149_audio.vhd:833:44  */
  assign n324_o = n323_o & en_cnt_x;
  /* ym2149_audio.vhd:833:23  */
  assign n325_o = n324_o ? 5'b00000 : n328_o;
  /* ym2149_audio.vhd:835:19  */
  assign n327_o = noise_cnt_r + 5'b00001;
  /* ym2149_audio.vhd:833:79  */
  assign n328_o = en_cnt_r ? n327_o : noise_cnt_r;
  /* ym2149_audio.vhd:838:44  */
  assign n331_o = $unsigned(noise_period_s) < $unsigned(5'b00101);
  /* ym2149_audio.vhd:838:24  */
  assign n332_o = n331_o ? 1'b1 : 1'b0;
  /* ym2149_audio.vhd:842:11  */
  assign n335_o = flatline_n_s ? 1'b1 : n339_o;
  /* ym2149_audio.vhd:844:7  */
  assign n336_o = ~noise_ff_r;
  /* ym2149_audio.vhd:844:59  */
  assign n337_o = $unsigned(noise_cnt_r) >= $unsigned(noise_period_s);
  /* ym2149_audio.vhd:844:43  */
  assign n338_o = n337_o & en_cnt_x;
  /* ym2149_audio.vhd:842:35  */
  assign n339_o = n338_o ? n336_o : noise_ff_r;
  /* ym2149_audio.vhd:851:32  */
  assign n340_o = noise_lfsr_r[3]; // extract
  /* ym2149_audio.vhd:851:52  */
  assign n341_o = noise_lfsr_r[0]; // extract
  /* ym2149_audio.vhd:851:36  */
  assign n342_o = n340_o ^ n341_o;
  /* ym2149_audio.vhd:852:45  */
  assign n343_o = noise_lfsr_r[16:1]; // extract
  /* ym2149_audio.vhd:852:31  */
  assign n344_o = {noise_fb_s, n343_o};
  /* ym2149_audio.vhd:853:27  */
  assign n345_o = noise_lfsr_r[0]; // extract
  /* ym2149_audio.vhd:861:20  */
  assign n349_o = ~reset_n_i;
  /* ym2149_audio.vhd:870:24  */
  assign n350_o = ~noise_ff_r;
  /* ym2149_audio.vhd:870:30  */
  assign n351_o = noise_ff_x & n350_o;
  /* ym2149_audio.vhd:866:7  */
  assign n352_o = n355_o ? noise_lfsr_x : noise_lfsr_r;
  /* ym2149_audio.vhd:866:7  */
  assign n353_o = en_int_clk_psg_s ? noise_cnt_x : noise_cnt_r;
  /* ym2149_audio.vhd:866:7  */
  assign n354_o = en_int_clk_psg_s ? noise_ff_x : noise_ff_r;
  /* ym2149_audio.vhd:866:7  */
  assign n355_o = n351_o & en_int_clk_psg_s;
  /* ym2149_audio.vhd:861:7  */
  assign n357_o = n349_o ? 5'b00000 : n353_o;
  /* ym2149_audio.vhd:861:7  */
  assign n359_o = n349_o ? 1'b1 : n354_o;
  /* ym2149_audio.vhd:861:7  */
  assign n361_o = n349_o ? 17'b10000000000000000 : n352_o;
  /* ym2149_audio.vhd:891:33  */
  assign n366_o = ch_a_tone_en_n_s | tone_a_r;
  /* ym2149_audio.vhd:891:69  */
  assign n367_o = ch_a_noise_en_n_s | noise_s;
  /* ym2149_audio.vhd:891:46  */
  assign n368_o = n366_o & n367_o;
  /* ym2149_audio.vhd:892:33  */
  assign n369_o = ch_b_tone_en_n_s | tone_b_r;
  /* ym2149_audio.vhd:892:69  */
  assign n370_o = ch_b_noise_en_n_s | noise_s;
  /* ym2149_audio.vhd:892:46  */
  assign n371_o = n369_o & n370_o;
  /* ym2149_audio.vhd:893:33  */
  assign n372_o = ch_c_tone_en_n_s | tone_c_r;
  /* ym2149_audio.vhd:893:69  */
  assign n373_o = ch_c_noise_en_n_s | noise_s;
  /* ym2149_audio.vhd:893:46  */
  assign n374_o = n372_o & n373_o;
  /* ym2149_audio.vhd:914:58  */
  assign n376_o = $unsigned(env_cnt_r) >= $unsigned(env_period_s);
  /* ym2149_audio.vhd:914:44  */
  assign n377_o = n376_o & en_cnt_x;
  /* ym2149_audio.vhd:914:23  */
  assign n378_o = n377_o ? 16'b0000000000000000 : n381_o;
  /* ym2149_audio.vhd:916:17  */
  assign n380_o = env_cnt_r + 16'b0000000000000001;
  /* ym2149_audio.vhd:914:75  */
  assign n381_o = en_cnt_r ? n380_o : env_cnt_r;
  /* ym2149_audio.vhd:921:7  */
  assign n382_o = ~env_ff_r;
  /* ym2149_audio.vhd:921:55  */
  assign n383_o = $unsigned(env_cnt_r) >= $unsigned(env_period_s);
  /* ym2149_audio.vhd:921:41  */
  assign n384_o = n383_o & en_cnt_x;
  /* ym2149_audio.vhd:921:20  */
  assign n385_o = n384_o ? n382_o : env_ff_r;
  /* ym2149_audio.vhd:926:18  */
  assign n386_o = ~reset_n_i;
  /* ym2149_audio.vhd:926:33  */
  assign n387_o = n386_o | env_shape_wr_r;
  /* ym2149_audio.vhd:930:35  */
  assign n389_o = hold_ff_x ? 5'b11111 : n391_o;
  /* ym2149_audio.vhd:930:73  */
  assign n391_o = shape_cnt_r + 5'b00001;
  /* ym2149_audio.vhd:952:23  */
  assign n395_o = ~hold_ff_r;
  /* ym2149_audio.vhd:952:42  */
  assign n396_o = env_ff_r != env_ff_x;
  /* ym2149_audio.vhd:952:29  */
  assign n397_o = n396_o & n395_o;
  /* ym2149_audio.vhd:945:7  */
  assign n398_o = n401_o ? shape_cnt_x : shape_cnt_r;
  /* ym2149_audio.vhd:945:7  */
  assign n399_o = en_int_clk_psg_s ? env_cnt_x : env_cnt_r;
  /* ym2149_audio.vhd:945:7  */
  assign n400_o = en_int_clk_psg_s ? env_ff_x : env_ff_r;
  /* ym2149_audio.vhd:945:7  */
  assign n401_o = n397_o & en_int_clk_psg_s;
  /* ym2149_audio.vhd:940:7  */
  assign n403_o = env_rst_s ? 16'b0000000000000000 : n399_o;
  /* ym2149_audio.vhd:940:7  */
  assign n405_o = env_rst_s ? 1'b1 : n400_o;
  /* ym2149_audio.vhd:940:7  */
  assign n407_o = env_rst_s ? 5'b00000 : n398_o;
  /* ym2149_audio.vhd:1013:53  */
  assign n413_o = shape_cnt_r == 5'b11111;
  /* ym2149_audio.vhd:1013:36  */
  assign n414_o = n413_o ? env_continue_s : continue_ff_r;
  /* ym2149_audio.vhd:1018:17  */
  assign n415_o = ~attack_ff_r;
  /* ym2149_audio.vhd:1018:33  */
  assign n416_o = env_attack_s ? n415_o : attack_ff_r;
  /* ym2149_audio.vhd:1022:7  */
  assign n417_o = ~attack_ff_r;
  /* ym2149_audio.vhd:1022:40  */
  assign n419_o = shape_cnt_r == 5'b11111;
  /* ym2149_audio.vhd:1022:45  */
  assign n420_o = env_alternate_s & n419_o;
  /* ym2149_audio.vhd:1022:23  */
  assign n421_o = n420_o ? n417_o : attack_ff_r;
  /* ym2149_audio.vhd:1028:45  */
  assign n423_o = shape_cnt_r == 5'b11111;
  /* ym2149_audio.vhd:1028:28  */
  assign n424_o = n423_o ? env_hold_s : hold_ff_r;
  /* ym2149_audio.vhd:1031:42  */
  assign n426_o = ~continue_ff_r;
  /* ym2149_audio.vhd:1031:23  */
  assign n427_o = n426_o ? 5'b00000 : n430_o;
  /* ym2149_audio.vhd:1032:7  */
  assign n428_o = ~shape_cnt_r;
  /* ym2149_audio.vhd:1032:42  */
  assign n429_o = ~env_sel_s;
  /* ym2149_audio.vhd:1031:48  */
  assign n430_o = n429_o ? n428_o : shape_cnt_r;
  /* ym2149_audio.vhd:1035:33  */
  assign n433_o = 5'b11111 - env_out_s;
  /* ym2149_audio.vhd:1053:23  */
  assign n439_o = ~hold_ff_r;
  /* ym2149_audio.vhd:1053:42  */
  assign n440_o = env_ff_r != env_ff_x;
  /* ym2149_audio.vhd:1053:29  */
  assign n441_o = n440_o & n439_o;
  /* ym2149_audio.vhd:1048:7  */
  assign n442_o = n445_o ? continue_ff_x : continue_ff_r;
  /* ym2149_audio.vhd:1048:7  */
  assign n443_o = n446_o ? attack_ff_x : attack_ff_r;
  /* ym2149_audio.vhd:1048:7  */
  assign n444_o = n447_o ? hold_ff_x : hold_ff_r;
  /* ym2149_audio.vhd:1048:7  */
  assign n445_o = n441_o & en_int_clk_psg_s;
  /* ym2149_audio.vhd:1048:7  */
  assign n446_o = n441_o & en_int_clk_psg_s;
  /* ym2149_audio.vhd:1048:7  */
  assign n447_o = n441_o & en_int_clk_psg_s;
  /* ym2149_audio.vhd:1043:7  */
  assign n449_o = env_rst_s ? 1'b1 : n442_o;
  /* ym2149_audio.vhd:1043:7  */
  assign n451_o = env_rst_s ? 1'b0 : n443_o;
  /* ym2149_audio.vhd:1043:7  */
  assign n453_o = env_rst_s ? 1'b0 : n444_o;
  /* ym2149_audio.vhd:1084:37  */
  assign n459_o = ~mix_a_s;
  /* ym2149_audio.vhd:1084:24  */
  assign n460_o = n459_o ? 12'b000000000000 : n462_o;
  /* ym2149_audio.vhd:1085:37  */
  assign n461_o = ~ch_a_mode_s;
  /* ym2149_audio.vhd:1084:43  */
  assign n462_o = n461_o ? ch_a_level_r : dac_env_level_s;
  /* ym2149_audio.vhd:1089:37  */
  assign n464_o = ~mix_b_s;
  /* ym2149_audio.vhd:1089:24  */
  assign n465_o = n464_o ? 12'b000000000000 : n467_o;
  /* ym2149_audio.vhd:1090:37  */
  assign n466_o = ~ch_b_mode_s;
  /* ym2149_audio.vhd:1089:43  */
  assign n467_o = n466_o ? ch_b_level_r : dac_env_level_s;
  /* ym2149_audio.vhd:1094:37  */
  assign n469_o = ~mix_c_s;
  /* ym2149_audio.vhd:1094:24  */
  assign n470_o = n469_o ? 12'b000000000000 : n472_o;
  /* ym2149_audio.vhd:1095:37  */
  assign n471_o = ~ch_c_mode_s;
  /* ym2149_audio.vhd:1094:43  */
  assign n472_o = n471_o ? ch_c_level_r : dac_env_level_s;
  /* ym2149_audio.vhd:1120:28  */
  assign n477_o = {2'b00, dac_a_r};
  /* ym2149_audio.vhd:1120:47  */
  assign n479_o = {2'b00, dac_b_r};
  /* ym2149_audio.vhd:1120:39  */
  assign n480_o = n477_o + n479_o;
  /* ym2149_audio.vhd:1120:66  */
  assign n482_o = {2'b00, dac_c_r};
  /* ym2149_audio.vhd:1120:58  */
  assign n483_o = n480_o + n482_o;
  /* ym2149_audio.vhd:1139:51  */
  assign n493_o = ~ch_a_mode_s;
  /* ym2149_audio.vhd:1139:34  */
  assign n494_o = n493_o ? ch_a_level_r : dac_env_level_s;
  /* ym2149_audio.vhd:1140:51  */
  assign n495_o = ~ch_b_mode_s;
  /* ym2149_audio.vhd:1140:34  */
  assign n496_o = n495_o ? ch_b_level_r : dac_env_level_s;
  /* ym2149_audio.vhd:1141:51  */
  assign n497_o = ~ch_c_mode_s;
  /* ym2149_audio.vhd:1141:34  */
  assign n498_o = n497_o ? ch_c_level_r : dac_env_level_s;
  /* ym2149_audio.vhd:1145:21  */
  assign n500_o = level_a_env_s - 12'b100000000000;
  /* ym2149_audio.vhd:1147:29  */
  assign n501_o = ch_a_tone_en_n_s & ch_a_noise_en_n_s;
  /* ym2149_audio.vhd:1147:52  */
  assign n502_o = n501_o | flatline_a_s;
  /* ym2149_audio.vhd:1151:12  */
  assign n503_o = ~ch_a_noise_en_n_s;
  /* ym2149_audio.vhd:1151:35  */
  assign n504_o = n503_o & flatline_n_s;
  /* ym2149_audio.vhd:1149:23  */
  assign n505_o = n502_o | n504_o;
  /* ym2149_audio.vhd:1145:30  */
  assign n506_o = n505_o ? n500_o : n514_o;
  /* ym2149_audio.vhd:1154:32  */
  assign n507_o = level_a_env_s[11:1]; // extract
  /* ym2149_audio.vhd:1154:15  */
  assign n508_o = ~n507_o;
  /* ym2149_audio.vhd:1154:12  */
  assign n510_o = {1'b1, n508_o};
  /* ym2149_audio.vhd:1154:48  */
  assign n512_o = n510_o + 12'b000000000001;
  /* ym2149_audio.vhd:1154:65  */
  assign n513_o = ~mix_a_s;
  /* ym2149_audio.vhd:1151:60  */
  assign n514_o = n513_o ? n512_o : n517_o;
  /* ym2149_audio.vhd:1155:32  */
  assign n515_o = level_a_env_s[11:1]; // extract
  /* ym2149_audio.vhd:1155:12  */
  assign n517_o = {1'b0, n515_o};
  /* ym2149_audio.vhd:1158:21  */
  assign n519_o = level_b_env_s - 12'b100000000000;
  /* ym2149_audio.vhd:1159:29  */
  assign n520_o = ch_b_tone_en_n_s & ch_b_noise_en_n_s;
  /* ym2149_audio.vhd:1159:52  */
  assign n521_o = n520_o | flatline_b_s;
  /* ym2149_audio.vhd:1161:12  */
  assign n522_o = ~ch_b_noise_en_n_s;
  /* ym2149_audio.vhd:1161:35  */
  assign n523_o = n522_o & flatline_n_s;
  /* ym2149_audio.vhd:1160:23  */
  assign n524_o = n521_o | n523_o;
  /* ym2149_audio.vhd:1158:30  */
  assign n525_o = n524_o ? n519_o : n533_o;
  /* ym2149_audio.vhd:1162:32  */
  assign n526_o = level_b_env_s[11:1]; // extract
  /* ym2149_audio.vhd:1162:15  */
  assign n527_o = ~n526_o;
  /* ym2149_audio.vhd:1162:12  */
  assign n529_o = {1'b1, n527_o};
  /* ym2149_audio.vhd:1162:48  */
  assign n531_o = n529_o + 12'b000000000001;
  /* ym2149_audio.vhd:1162:65  */
  assign n532_o = ~mix_b_s;
  /* ym2149_audio.vhd:1161:60  */
  assign n533_o = n532_o ? n531_o : n536_o;
  /* ym2149_audio.vhd:1163:32  */
  assign n534_o = level_b_env_s[11:1]; // extract
  /* ym2149_audio.vhd:1163:12  */
  assign n536_o = {1'b0, n534_o};
  /* ym2149_audio.vhd:1166:21  */
  assign n538_o = level_c_env_s - 12'b100000000000;
  /* ym2149_audio.vhd:1167:29  */
  assign n539_o = ch_c_tone_en_n_s & ch_c_noise_en_n_s;
  /* ym2149_audio.vhd:1167:52  */
  assign n540_o = n539_o | flatline_c_s;
  /* ym2149_audio.vhd:1169:12  */
  assign n541_o = ~ch_c_noise_en_n_s;
  /* ym2149_audio.vhd:1169:35  */
  assign n542_o = n541_o & flatline_n_s;
  /* ym2149_audio.vhd:1168:23  */
  assign n543_o = n540_o | n542_o;
  /* ym2149_audio.vhd:1166:30  */
  assign n544_o = n543_o ? n538_o : n552_o;
  /* ym2149_audio.vhd:1170:32  */
  assign n545_o = level_c_env_s[11:1]; // extract
  /* ym2149_audio.vhd:1170:15  */
  assign n546_o = ~n545_o;
  /* ym2149_audio.vhd:1170:12  */
  assign n548_o = {1'b1, n546_o};
  /* ym2149_audio.vhd:1170:48  */
  assign n550_o = n548_o + 12'b000000000001;
  /* ym2149_audio.vhd:1170:65  */
  assign n551_o = ~mix_c_s;
  /* ym2149_audio.vhd:1169:60  */
  assign n552_o = n551_o ? n550_o : n555_o;
  /* ym2149_audio.vhd:1171:32  */
  assign n553_o = level_c_env_s[11:1]; // extract
  /* ym2149_audio.vhd:1171:12  */
  assign n555_o = {1'b0, n553_o};
  /* ym2149_audio.vhd:1189:19  */
  assign n559_o = sign_a_r[11]; // extract
  /* ym2149_audio.vhd:1189:34  */
  assign n560_o = sign_a_r[11]; // extract
  /* ym2149_audio.vhd:1189:24  */
  assign n561_o = {n559_o, n560_o};
  /* ym2149_audio.vhd:1189:39  */
  assign n562_o = {n561_o, sign_a_r};
  /* ym2149_audio.vhd:1190:19  */
  assign n563_o = sign_b_r[11]; // extract
  /* ym2149_audio.vhd:1190:34  */
  assign n564_o = sign_b_r[11]; // extract
  /* ym2149_audio.vhd:1190:24  */
  assign n565_o = {n563_o, n564_o};
  /* ym2149_audio.vhd:1190:39  */
  assign n566_o = {n565_o, sign_b_r};
  /* ym2149_audio.vhd:1189:51  */
  assign n567_o = n562_o + n566_o;
  /* ym2149_audio.vhd:1191:19  */
  assign n568_o = sign_c_r[11]; // extract
  /* ym2149_audio.vhd:1191:34  */
  assign n569_o = sign_c_r[11]; // extract
  /* ym2149_audio.vhd:1191:24  */
  assign n570_o = {n568_o, n569_o};
  /* ym2149_audio.vhd:1191:39  */
  assign n571_o = {n570_o, sign_c_r};
  /* ym2149_audio.vhd:1190:51  */
  assign n572_o = n567_o + n571_o;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n582_q <= n152_o;
  initial
    n582_q = 4'b0000;
  /* ym2149_audio.vhd:387:28  */
  always @(posedge clk_i)
    n583_q <= data_i;
  initial
    n583_q = 8'b00000000;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n584_q <= n154_o;
  initial
    n584_q = 8'b00000000;
  /* ym2149_audio.vhd:387:28  */
  always @(posedge clk_i)
    n585_q <= n50_o;
  initial
    n585_q = 2'b00;
  /* ym2149_audio.vhd:387:28  */
  always @(posedge clk_i)
    n586_q <= sel_n_i;
  initial
    n586_q = 1'b1;
  /* ym2149_audio.vhd:585:4  */
  assign n587_o = en_clk_psg_i ? sel_ff_x : sel_ff_r;
  /* ym2149_audio.vhd:585:4  */
  always @(posedge clk_i)
    n588_q <= n587_o;
  initial
    n588_q = 1'b1;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n589_q <= n156_o;
  initial
    n589_q = 128'b00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n590_q <= n158_o;
  initial
    n590_q = 12'b000000000000;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n591_q <= n160_o;
  initial
    n591_q = 12'b000000000000;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n592_q <= n162_o;
  initial
    n592_q = 12'b000000000000;
  /* ym2149_audio.vhd:603:4  */
  always @(posedge clk_i)
    n593_q <= n233_o;
  initial
    n593_q = 3'b000;
  /* ym2149_audio.vhd:603:4  */
  always @(posedge clk_i)
    n594_q <= n235_o;
  initial
    n594_q = 1'b0;
  /* ym2149_audio.vhd:776:4  */
  always @(posedge clk_i)
    n595_q <= n304_o;
  initial
    n595_q = 12'b000000000000;
  /* ym2149_audio.vhd:776:4  */
  always @(posedge clk_i)
    n596_q <= n306_o;
  initial
    n596_q = 1'b1;
  /* ym2149_audio.vhd:776:4  */
  always @(posedge clk_i)
    n597_q <= n308_o;
  initial
    n597_q = 12'b000000000000;
  /* ym2149_audio.vhd:776:4  */
  always @(posedge clk_i)
    n598_q <= n310_o;
  initial
    n598_q = 1'b1;
  /* ym2149_audio.vhd:776:4  */
  always @(posedge clk_i)
    n599_q <= n312_o;
  initial
    n599_q = 12'b000000000000;
  /* ym2149_audio.vhd:776:4  */
  always @(posedge clk_i)
    n600_q <= n314_o;
  initial
    n600_q = 1'b1;
  /* ym2149_audio.vhd:859:4  */
  always @(posedge clk_i)
    n601_q <= n357_o;
  initial
    n601_q = 5'b00000;
  /* ym2149_audio.vhd:859:4  */
  always @(posedge clk_i)
    n602_q <= n359_o;
  initial
    n602_q = 1'b1;
  /* ym2149_audio.vhd:859:4  */
  always @(posedge clk_i)
    n603_q <= n361_o;
  initial
    n603_q = 17'b10000000000000000;
  /* ym2149_audio.vhd:492:4  */
  always @(posedge clk_i)
    n604_q <= n164_o;
  initial
    n604_q = 1'b0;
  /* ym2149_audio.vhd:937:4  */
  always @(posedge clk_i)
    n605_q <= n403_o;
  initial
    n605_q = 16'b0000000000000000;
  /* ym2149_audio.vhd:937:4  */
  always @(posedge clk_i)
    n606_q <= n405_o;
  initial
    n606_q = 1'b1;
  /* ym2149_audio.vhd:937:4  */
  always @(posedge clk_i)
    n607_q <= n407_o;
  initial
    n607_q = 5'b00000;
  /* ym2149_audio.vhd:1040:4  */
  always @(posedge clk_i)
    n608_q <= n449_o;
  initial
    n608_q = 1'b1;
  /* ym2149_audio.vhd:1040:4  */
  always @(posedge clk_i)
    n609_q <= n451_o;
  initial
    n609_q = 1'b0;
  /* ym2149_audio.vhd:1040:4  */
  always @(posedge clk_i)
    n610_q <= n453_o;
  initial
    n610_q = 1'b0;
  /* ym2149_audio.vhd:1112:4  */
  assign n611_o = en_clk_psg_i ? level_a_s : dac_a_r;
  /* ym2149_audio.vhd:1112:4  */
  always @(posedge clk_i)
    n612_q <= n611_o;
  initial
    n612_q = 12'b000000000000;
  /* ym2149_audio.vhd:1112:4  */
  assign n613_o = en_clk_psg_i ? level_b_s : dac_b_r;
  /* ym2149_audio.vhd:1112:4  */
  always @(posedge clk_i)
    n614_q <= n613_o;
  initial
    n614_q = 12'b000000000000;
  /* ym2149_audio.vhd:1112:4  */
  assign n615_o = en_clk_psg_i ? level_c_s : dac_c_r;
  /* ym2149_audio.vhd:1112:4  */
  always @(posedge clk_i)
    n616_q <= n615_o;
  initial
    n616_q = 12'b000000000000;
  /* ym2149_audio.vhd:1112:4  */
  assign n617_o = en_clk_psg_i ? n483_o : sum_audio_r;
  /* ym2149_audio.vhd:1112:4  */
  always @(posedge clk_i)
    n618_q <= n617_o;
  initial
    n618_q = 14'b00000000000000;
  /* ym2149_audio.vhd:1180:4  */
  assign n619_o = en_clk_psg_i ? sign_a_x : sign_a_r;
  /* ym2149_audio.vhd:1180:4  */
  always @(posedge clk_i)
    n620_q <= n619_o;
  initial
    n620_q = 12'b000000000000;
  /* ym2149_audio.vhd:1180:4  */
  assign n621_o = en_clk_psg_i ? sign_b_x : sign_b_r;
  /* ym2149_audio.vhd:1180:4  */
  always @(posedge clk_i)
    n622_q <= n621_o;
  initial
    n622_q = 12'b000000000000;
  /* ym2149_audio.vhd:1180:4  */
  assign n623_o = en_clk_psg_i ? sign_c_x : sign_c_r;
  /* ym2149_audio.vhd:1180:4  */
  always @(posedge clk_i)
    n624_q <= n623_o;
  initial
    n624_q = 12'b000000000000;
  /* ym2149_audio.vhd:1180:4  */
  assign n625_o = en_clk_psg_i ? n572_o : pcm14s_r;
  /* ym2149_audio.vhd:1180:4  */
  always @(posedge clk_i)
    n626_q <= n625_o;
  initial
    n626_q = 14'b00000000000000;
  /* ym2149_audio.vhd:176:6  */
  function [11:0] dac_lookup;
    input [4:0] address;
    begin
      case (address)
        5'd31: dac_lookup = 12'b000000000000;
        5'd30: dac_lookup = 12'b000000010111;
        5'd29: dac_lookup = 12'b000000011011;
        5'd28: dac_lookup = 12'b000000100001;
        5'd27: dac_lookup = 12'b000000100111;
        5'd26: dac_lookup = 12'b000000101110;
        5'd25: dac_lookup = 12'b000000110111;
        5'd24: dac_lookup = 12'b000001000001;
        5'd23: dac_lookup = 12'b000001001101;
        5'd22: dac_lookup = 12'b000001011100;
        5'd21: dac_lookup = 12'b000001101101;
        5'd20: dac_lookup = 12'b000010000001;
        5'd19: dac_lookup = 12'b000010011010;
        5'd18: dac_lookup = 12'b000010110111;
        5'd17: dac_lookup = 12'b000011011001;
        5'd16: dac_lookup = 12'b000100000010;
        5'd15: dac_lookup = 12'b000100110011;
        5'd14: dac_lookup = 12'b000101101101;
        5'd13: dac_lookup = 12'b000110110010;
        5'd12: dac_lookup = 12'b001000000100;
        5'd11: dac_lookup = 12'b001001100101;
        5'd10: dac_lookup = 12'b001011011000;
        5'd9: dac_lookup = 12'b001101100001;
        5'd8: dac_lookup = 12'b010000000101;
        5'd7: dac_lookup = 12'b010011000111;
        5'd6: dac_lookup = 12'b010110101101;
        5'd5: dac_lookup = 12'b011010111111;
        5'd4: dac_lookup = 12'b100000000100;
        5'd3: dac_lookup = 12'b100110000111;
        5'd2: dac_lookup = 12'b101101010011;
        5'd1: dac_lookup = 12'b110101110110;
        5'd0: dac_lookup = 12'b111111111111;
        default: dac_lookup = 12'd0;
      endcase
    end
  endfunction
  assign n628_data = dac_lookup(n433_o);
  assign n629_data = dac_lookup(n93_o);
  /* ym2149_audio.vhd:1035:33  */
  /* ym2149_audio.vhd:449:33  */
  /* ym2149_audio.vhd:449:32  */
  assign n630_o = reg_file_ar[7:0]; // extract
  /* ym2149_audio.vhd:1035:32  */
  assign n631_o = reg_file_ar[15:8]; // extract
  /* ym2149_audio.vhd:175:6  */
  assign n632_o = reg_file_ar[23:16]; // extract
  /* ym2149_audio.vhd:174:6  */
  assign n633_o = reg_file_ar[31:24]; // extract
  /* ym2149_audio.vhd:173:6  */
  assign n634_o = reg_file_ar[39:32]; // extract
  /* ym2149_audio.vhd:172:6  */
  assign n635_o = reg_file_ar[47:40]; // extract
  /* ym2149_audio.vhd:171:11  */
  assign n636_o = reg_file_ar[55:48]; // extract
  /* ym2149_audio.vhd:170:11  */
  assign n637_o = reg_file_ar[63:56]; // extract
  /* ym2149_audio.vhd:167:6  */
  assign n638_o = reg_file_ar[71:64]; // extract
  assign n639_o = reg_file_ar[79:72]; // extract
  /* ym2149_audio.vhd:1180:4  */
  assign n640_o = reg_file_ar[87:80]; // extract
  /* ym2149_audio.vhd:1180:4  */
  assign n641_o = reg_file_ar[95:88]; // extract
  /* ym2149_audio.vhd:1180:4  */
  assign n642_o = reg_file_ar[103:96]; // extract
  /* ym2149_audio.vhd:1180:4  */
  assign n643_o = reg_file_ar[111:104]; // extract
  /* ym2149_audio.vhd:1177:4  */
  assign n644_o = reg_file_ar[119:112]; // extract
  assign n645_o = reg_file_ar[127:120]; // extract
  /* ym2149_audio.vhd:526:36  */
  assign n646_o = n127_o[1:0]; // extract
  /* ym2149_audio.vhd:526:36  */
  always @*
    case (n646_o)
      2'b00: n647_o = n630_o;
      2'b01: n647_o = n631_o;
      2'b10: n647_o = n632_o;
      2'b11: n647_o = n633_o;
    endcase
  /* ym2149_audio.vhd:526:36  */
  assign n648_o = n127_o[1:0]; // extract
  /* ym2149_audio.vhd:526:36  */
  always @*
    case (n648_o)
      2'b00: n649_o = n634_o;
      2'b01: n649_o = n635_o;
      2'b10: n649_o = n636_o;
      2'b11: n649_o = n637_o;
    endcase
  /* ym2149_audio.vhd:526:36  */
  assign n650_o = n127_o[1:0]; // extract
  /* ym2149_audio.vhd:526:36  */
  always @*
    case (n650_o)
      2'b00: n651_o = n638_o;
      2'b01: n651_o = n639_o;
      2'b10: n651_o = n640_o;
      2'b11: n651_o = n641_o;
    endcase
  /* ym2149_audio.vhd:526:36  */
  assign n652_o = n127_o[1:0]; // extract
  /* ym2149_audio.vhd:526:36  */
  always @*
    case (n652_o)
      2'b00: n653_o = n642_o;
      2'b01: n653_o = n643_o;
      2'b10: n653_o = n644_o;
      2'b11: n653_o = n645_o;
    endcase
  /* ym2149_audio.vhd:526:36  */
  assign n654_o = n127_o[3:2]; // extract
  /* ym2149_audio.vhd:526:36  */
  always @*
    case (n654_o)
      2'b00: n655_o = n647_o;
      2'b01: n655_o = n649_o;
      2'b10: n655_o = n651_o;
      2'b11: n655_o = n653_o;
    endcase
  /* ym2149_audio.vhd:528:13  */
  assign n656_o = n132_o[3]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n657_o = ~n656_o;
  /* ym2149_audio.vhd:528:13  */
  assign n658_o = n132_o[2]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n659_o = ~n658_o;
  /* ym2149_audio.vhd:528:13  */
  assign n660_o = n657_o & n659_o;
  /* ym2149_audio.vhd:528:13  */
  assign n661_o = n657_o & n658_o;
  /* ym2149_audio.vhd:528:13  */
  assign n662_o = n656_o & n659_o;
  /* ym2149_audio.vhd:528:13  */
  assign n663_o = n656_o & n658_o;
  /* ym2149_audio.vhd:528:13  */
  assign n664_o = n132_o[1]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n665_o = ~n664_o;
  /* ym2149_audio.vhd:528:13  */
  assign n666_o = n660_o & n665_o;
  /* ym2149_audio.vhd:528:13  */
  assign n667_o = n660_o & n664_o;
  /* ym2149_audio.vhd:528:13  */
  assign n668_o = n661_o & n665_o;
  /* ym2149_audio.vhd:528:13  */
  assign n669_o = n661_o & n664_o;
  /* ym2149_audio.vhd:528:13  */
  assign n670_o = n662_o & n665_o;
  /* ym2149_audio.vhd:528:13  */
  assign n671_o = n662_o & n664_o;
  /* ym2149_audio.vhd:528:13  */
  assign n672_o = n663_o & n665_o;
  /* ym2149_audio.vhd:528:13  */
  assign n673_o = n663_o & n664_o;
  /* ym2149_audio.vhd:528:13  */
  assign n674_o = n132_o[0]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n675_o = ~n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n676_o = n666_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n677_o = n666_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n678_o = n667_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n679_o = n667_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n680_o = n668_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n681_o = n668_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n682_o = n669_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n683_o = n669_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n684_o = n670_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n685_o = n670_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n686_o = n671_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n687_o = n671_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n688_o = n672_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n689_o = n672_o & n674_o;
  /* ym2149_audio.vhd:528:13  */
  assign n690_o = n673_o & n675_o;
  /* ym2149_audio.vhd:528:13  */
  assign n691_o = n673_o & n674_o;
  assign n692_o = reg_file_ar[7:0]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n693_o = n676_o ? data_i_r : n692_o;
  assign n694_o = reg_file_ar[15:8]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n695_o = n677_o ? data_i_r : n694_o;
  assign n696_o = reg_file_ar[23:16]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n697_o = n678_o ? data_i_r : n696_o;
  assign n698_o = reg_file_ar[31:24]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n699_o = n679_o ? data_i_r : n698_o;
  assign n700_o = reg_file_ar[39:32]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n701_o = n680_o ? data_i_r : n700_o;
  assign n702_o = reg_file_ar[47:40]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n703_o = n681_o ? data_i_r : n702_o;
  assign n704_o = reg_file_ar[55:48]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n705_o = n682_o ? data_i_r : n704_o;
  assign n706_o = reg_file_ar[63:56]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n707_o = n683_o ? data_i_r : n706_o;
  assign n708_o = reg_file_ar[71:64]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n709_o = n684_o ? data_i_r : n708_o;
  assign n710_o = reg_file_ar[79:72]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n711_o = n685_o ? data_i_r : n710_o;
  assign n712_o = reg_file_ar[87:80]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n713_o = n686_o ? data_i_r : n712_o;
  assign n714_o = reg_file_ar[95:88]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n715_o = n687_o ? data_i_r : n714_o;
  assign n716_o = reg_file_ar[103:96]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n717_o = n688_o ? data_i_r : n716_o;
  assign n718_o = reg_file_ar[111:104]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n719_o = n689_o ? data_i_r : n718_o;
  assign n720_o = reg_file_ar[119:112]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n721_o = n690_o ? data_i_r : n720_o;
  assign n722_o = reg_file_ar[127:120]; // extract
  /* ym2149_audio.vhd:528:13  */
  assign n723_o = n691_o ? data_i_r : n722_o;
  assign n724_o = {n723_o, n721_o, n719_o, n717_o, n715_o, n713_o, n711_o, n709_o, n707_o, n705_o, n703_o, n701_o, n699_o, n697_o, n695_o, n693_o};
endmodule

