// HuC6272 (KING) video
//
// Copyright (c) 2026 David Hunter
//
// This program is GPL licensed. See COPYING for the full license.

module huc6272_bgm
   #(parameter LAYER=0)
   (
    input         CLK,
    input         CE,
    input         RESn,

    // Register file
    input         rf_bgm_t rf_bgm,

    // Render control interface
    input         DCK,
    input         HSYNC_NEGEDGE,
    input         FETCH,
    input         RENDER,
    input [9:0]   RENDER_BG_COL,

    input [3:0]   BATPB,
    input         MDSA,
    input [1:0]   MDLA,
    input [2:0]   MDCCA,
    input [15:0]  MDA,
    input         MDSB,
    input [1:0]   MDLB,
    input [2:0]   MDCCB,
    input [15:0]  MDB,

    output        PDMODE,
    output [23:0] PD,
    output        PDKEY,
    output        PDE
    );

wire rotate = rf_bgm.rsw & (LAYER == 0);

wire cgbank = rf_bgm.bgp[LAYER].cg[7];

wire format_clr_4   = ((rf_bgm.bgp[LAYER].format == BGF_INT_DOT_4) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_4));
wire format_clr_16  = ((rf_bgm.bgp[LAYER].format == BGF_INT_DOT_16) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_16));
wire format_clr_256 = ((rf_bgm.bgp[LAYER].format == BGF_INT_DOT_256) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_256));
wire format_clr_64k = ((rf_bgm.bgp[LAYER].format == BGF_INT_DOT_64K) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_64K) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_DOT_64K));
wire format_clr_16m = ((rf_bgm.bgp[LAYER].format == BGF_INT_DOT_16M) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_16M) |
                       (rf_bgm.bgp[LAYER].format == BGF_EXT_DOT_16M));

wire format_pal_bank = ((rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_4) |
                        (rf_bgm.bgp[LAYER].format == BGF_EXT_BLK_16));

wire [2:0] col0 = rf_bgm.bgp[LAYER].bsx[2:0];

logic               mds;
logic [1:0]         mdl;
logic [2:0]         mdcc;
logic [15:0]        md;

assign mds = cgbank ? MDSB : MDSA;
assign mdl = cgbank ? MDLB : MDLA;
assign mdcc = cgbank ? MDCCB : MDCCA;
assign md = cgbank ? MDB : MDA;

logic               init;
logic               cgfce;
logic [2:0]         pdwa, pdra;
logic [22:0]        pdrout;
logic [2:0]         pdcc;
logic [22:0]        cgrd_in;
logic [2:0]         cgcol, cgccnt, cgcc;
logic [3:0]         cgpb;
logic [31:0]        cgrd;
logic               cgra;
logic               render_d, render_dd;
logic               cgpdm, cgpdmo;
logic [23:0]        cgpd, cgpdo; // {Y,U,V}
logic               cgpdkey, cgpdkeyo;
logic               cgpdeo;

wire cgrce = DCK;

assign cgfce = mds & (mdl == LAYER);

always @(posedge CLK) begin
    // A brief delay to let register file update
    if (DCK)
        init <= HSYNC_NEGEDGE;
end

// Pixel data buffer
//
// Up to 8x 16-bit words arrive every 8x pixel clocks.  To align BG
// layers, all 8 pixels are buffered.  For rotated BG0, words arrive
// every pixel clock.  CG column (valid for rotated) and BAT palette
// bank is paired with the pixel data.  Zero output when MPSW=0,
// matching Mednafen.
//
dpram #(.addr_width(3), .data_width(23), .disable_value('0)) pdram
   (
    .clock(CLK),
    .address_a(pdwa),
    .data_a({BATPB, mdcc, md}),
    .enable_a(1'b1),
    .wren_a(cgfce),
    .q_a(),
    .cs_a(1'b1),

    .address_b(pdra),
    .data_b('0),
    .enable_b(1'b1),
    .wren_b('0),
    .q_b(pdrout),
    .cs_b(rf_bgm.mpsw)
    );

//assign pdcc = cgccnt;

logic [2:0] pdra0;
always @* begin
    pdra0 = 3'd0;
    case (rf_bgm.bgp[LAYER].format)
        BGF_EXT_BLK_4:      pdra0[1:0] = col0[2:1];
        BGF_EXT_BLK_16:     pdra0[0] = col0[2];
        default: ;
    endcase
end

always @(posedge CLK) begin
    if (~RESn | init) begin
        pdwa <= '0;
        pdra <= pdra0;
        pdcc <= col0;
    end
    else begin
        if (cgfce) begin
            pdwa <= pdwa + 1'd1;
        end
        if (RENDER & cgrce) begin
            if ((format_clr_4   & &pdcc[2:0]) |
                (format_clr_16  & &pdcc[1:0]) |
                (format_clr_256 & &pdcc[0:0]) |
                (format_clr_64k | format_clr_16m) |
                rotate)
                pdra <= pdra + 1'd1;
            pdcc <= pdcc + 1'd1;
        end
    end
end

always @(posedge CLK) begin
    if (~RESn | init) begin
        render_d <= '0;
        cgrd_in <= '0;
        cgrd <= '0;
    end
    else if (cgrce) begin
        render_d <= RENDER;
        cgrd_in <= pdrout;
        if (1 | render_d) begin
            if (format_clr_16m) begin
                // Each 16M YUV pixel spans two 16-bit words
                if (cgra)
                    cgrd <= {cgrd_in[15:0], pdrout[15:0]};
            end
            else begin
                cgrd <= {16'b0, cgrd_in[15:0]};
                // CG column and BAT palette bank is split out here
                cgcol <= cgrd_in[18:16];
                cgpb <= cgrd_in[22:19];
            end
        end
    end
end

assign cgra = pdcc[0];

// Use U/V=128, because yuv2rgb converts all zeros to green.
localparam [23:0] PD_BLACK = {8'd0, 8'd128, 8'd128};

assign cgpdm = format_clr_64k | format_clr_16m; // 0=palette, 1=YUV

always @(posedge CLK) begin
    if (~RESn | init) begin
        render_dd <= '0;
        cgccnt <= col0;
    end
    else if (cgrce) begin
        render_dd <= render_d;
        if (render_dd)
            cgccnt <= cgccnt + 1'd1;
    end
end

assign cgcc = rotate ? cgcol : cgccnt;

// Select pixel data according to format and column.
// Merge in upper palette bits from BATD[15:12] for BGF_EXT_BLK_4/16.
always @* begin
    cgpd = cgpdm ? PD_BLACK : '0;
    cgpdkey = '0;
    if (render_dd) begin
        if (format_clr_4) begin
            case (cgcc[2:0])
                3'b000: cgpd[0+:2] = cgrd[14+:2];
                3'b001: cgpd[0+:2] = cgrd[12+:2];
                3'b010: cgpd[0+:2] = cgrd[10+:2];
                3'b011: cgpd[0+:2] = cgrd[08+:2];
                3'b100: cgpd[0+:2] = cgrd[06+:2];
                3'b101: cgpd[0+:2] = cgrd[04+:2];
                3'b110: cgpd[0+:2] = cgrd[02+:2];
                3'b111: cgpd[0+:2] = cgrd[00+:2];
            endcase
            cgpdkey = |cgpd[0+:2];
            if (format_pal_bank)
                cgpd[2+:4] = cgpb;
        end
        if (format_clr_16) begin
            case (cgcc[1:0])
                2'b00: cgpd[0+:4] = cgrd[12+:4];
                2'b01: cgpd[0+:4] = cgrd[08+:4];
                2'b10: cgpd[0+:4] = cgrd[04+:4];
                2'b11: cgpd[0+:4] = cgrd[00+:4];
            endcase
            cgpdkey = |cgpd[0+:4];
            if (format_pal_bank)
                cgpd[4+:4] = cgpb;
        end
        if (format_clr_256) begin
            cgpd[0+:8] = ~cgcc[0] ? cgrd[8+:8] : cgrd[0+:8];
            cgpdkey = |cgpd[0+:8];
        end
        if (format_clr_64k) begin
            cgpd[16+:8] = cgrd[8+:8];
            cgpd[8+:4] = cgrd[4+:4];
            cgpd[0+:4] = cgrd[0+:4];
            cgpdkey = |cgpd[16+:8];
        end
        if (format_clr_16m) begin
            // 16M CG is ordered in KRAM as {Y0,Y1,U,V}.
            cgpd[16+:8] = ~cgcc[0] ? cgrd[24+:8] : cgrd[16+:8];
            cgpd[0+:16] = cgrd[0+:16];
            cgpdkey = |cgpd[16+:8];
        end
    end
end

always @(posedge CLK) begin
    if (~RESn) begin
        cgpdmo <= '1;
        cgpdkeyo <= '0;
        cgpdo <= PD_BLACK;
        cgpdeo <= '0;
    end
    else if (cgrce) begin
        cgpdmo <= cgpdm;
        cgpdkeyo <= cgpdkey;
        cgpdo <= cgpd;
        cgpdeo <= render_dd;
    end
end

assign PDMODE = cgpdmo;
assign PDKEY = cgpdkeyo;
assign PD = cgpdo;
assign PDE = cgpdeo;

endmodule
