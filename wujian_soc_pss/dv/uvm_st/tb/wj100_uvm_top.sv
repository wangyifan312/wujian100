`timescale 1ns/100ps

module wj100_uvm_top;

  import uvm_pkg::*;
  import wj100_env_pkg::*;
  import wj100_test_pkg::*;

  localparam time CORE_JTG_TCLK_DURATION = 500ns;
  localparam time CLKMUX_EHS_CLK_DURATION = 25ns;
  localparam time CLKMUX_ELS_CLK_DURATION = 15258ns;

  logic i_ext_pad_clkmux_ehs_clk;
  logic i_ext_pad_clkmux_els_clk;
  logic i_ext_pad_rstgen_i_mcurst;
  logic jtag_clk;

  wire            PAD_GPIO_0;
  wire            PAD_GPIO_1;
  wire            PAD_GPIO_10;
  wire            PAD_GPIO_11;
  wire            PAD_GPIO_12;
  wire            PAD_GPIO_13;
  wire            PAD_GPIO_14;
  wire            PAD_GPIO_15;
  wire            PAD_GPIO_16;
  wire            PAD_GPIO_17;
  wire            PAD_GPIO_18;
  wire            PAD_GPIO_19;
  wire            PAD_GPIO_2;
  wire            PAD_GPIO_20;
  wire            PAD_GPIO_21;
  wire            PAD_GPIO_22;
  wire            PAD_GPIO_23;
  wire            PAD_GPIO_24;
  wire            PAD_GPIO_25;
  wire            PAD_GPIO_26;
  wire            PAD_GPIO_27;
  wire            PAD_GPIO_28;
  wire            PAD_GPIO_29;
  wire            PAD_GPIO_3;
  wire            PAD_GPIO_30;
  wire            PAD_GPIO_31;
  wire            PAD_GPIO_4;
  wire            PAD_GPIO_5;
  wire            PAD_GPIO_6;
  wire            PAD_GPIO_7;
  wire            PAD_GPIO_8;
  wire            PAD_GPIO_9;
  wire            PAD_JTAG_TCLK;
  wire            PAD_JTAG_TMS;
  wire            PAD_MCURST;
  wire            PAD_PWM_CH0;
  wire            PAD_PWM_CH1;
  wire            PAD_PWM_CH10;
  wire            PAD_PWM_CH11;
  wire            PAD_PWM_CH2;
  wire            PAD_PWM_CH3;
  wire            PAD_PWM_CH4;
  wire            PAD_PWM_CH5;
  wire            PAD_PWM_CH6;
  wire            PAD_PWM_CH7;
  wire            PAD_PWM_CH8;
  wire            PAD_PWM_CH9;
  wire            PAD_PWM_FAULT;
  wire            PAD_USI0_NSS;
  wire            PAD_USI0_SCLK;
  wire            PAD_USI0_SD0;
  wire            PAD_USI0_SD1;
  wire            PAD_USI1_NSS;
  wire            PAD_USI1_SCLK;
  wire            PAD_USI1_SD0;
  wire            PAD_USI1_SD1;
  wire            PAD_USI2_NSS;
  wire            PAD_USI2_SCLK;
  wire            PAD_USI2_SD0;
  wire            PAD_USI2_SD1;
  wire            PIN_EHS;
  wire            PIN_ELS;
  wire            POUT_EHS;
  wire            POUT_ELS;

  assign PIN_EHS       = i_ext_pad_clkmux_ehs_clk;
  assign PIN_ELS       = i_ext_pad_clkmux_els_clk;
  assign PAD_JTAG_TCLK = jtag_clk;
  assign PAD_JTAG_TMS  = 1'b1;
  assign PAD_MCURST    = i_ext_pad_rstgen_i_mcurst;

  initial begin
    i_ext_pad_clkmux_ehs_clk = 1'b0;
    forever #CLKMUX_EHS_CLK_DURATION i_ext_pad_clkmux_ehs_clk = ~i_ext_pad_clkmux_ehs_clk;
  end

  initial begin
    i_ext_pad_clkmux_els_clk = 1'b0;
    forever #CLKMUX_ELS_CLK_DURATION i_ext_pad_clkmux_els_clk = ~i_ext_pad_clkmux_els_clk;
  end

  initial begin
    jtag_clk = 1'b0;
    forever #CORE_JTG_TCLK_DURATION jtag_clk = ~jtag_clk;
  end

  initial begin
    i_ext_pad_rstgen_i_mcurst = 1'b0;
    #200ns;
    i_ext_pad_rstgen_i_mcurst = 1'b0;
    #20000ns;
    i_ext_pad_rstgen_i_mcurst = 1'b1;
  end

  wujian100_open_top x_wujian100_open_top (.*);

  wj100_ahb_mon_if  mon_if();
  wj100_ahb_mon_if  dma_mon_if();
  wj100_ctrl_if     ctrl_if();
  wj100_gpio_mon_if gpio_if();
  wj100_usi_uart_if usi_uart_if (
    .tx_src_pad(PAD_USI0_SD0),
    .rx_sink_pad(PAD_USI1_SCLK),
    .pad_mcurst(PAD_MCURST)
  );

  assign mon_if.clk    = x_wujian100_open_top.x_cpu_top.pad_core_clk;
  assign mon_if.rst_n  = x_wujian100_open_top.x_cpu_top.pad_core_rst_b;
  assign mon_if.htrans = x_wujian100_open_top.x_cpu_top.cpu_hmain0_m2_htrans[1:0];
  assign mon_if.hready = x_wujian100_open_top.x_cpu_top.hmain0_cpu_m2_hready;
  assign mon_if.haddr  = x_wujian100_open_top.x_cpu_top.cpu_hmain0_m2_haddr[31:0];
  assign mon_if.hwdata = x_wujian100_open_top.x_cpu_top.cpu_hmain0_m2_hwdata[31:0];
  assign mon_if.hrdata = x_wujian100_open_top.x_cpu_top.hmain0_cpu_m2_hrdata[31:0];
  assign mon_if.hwrite = x_wujian100_open_top.x_cpu_top.cpu_hmain0_m2_hwrite;

  assign dma_mon_if.clk    = x_wujian100_open_top.x_pdu_top.pmu_dmac0_hclk;
  assign dma_mon_if.rst_n  = x_wujian100_open_top.x_pdu_top.pmu_dmac0_hrst_b;
  assign dma_mon_if.htrans = x_wujian100_open_top.x_pdu_top.x_main_bus_top.dmac0_hmain0_m3_htrans[1:0];
  assign dma_mon_if.hready = x_wujian100_open_top.x_pdu_top.x_main_bus_top.hmain0_dmac0_m3_hready;
  assign dma_mon_if.haddr  = x_wujian100_open_top.x_pdu_top.x_main_bus_top.dmac0_hmain0_m3_haddr[31:0];
  assign dma_mon_if.hwdata = x_wujian100_open_top.x_pdu_top.x_main_bus_top.dmac0_hmain0_m3_hwdata[31:0];
  assign dma_mon_if.hrdata = x_wujian100_open_top.x_pdu_top.x_main_bus_top.hmain0_dmac0_m3_hrdata[31:0];
  assign dma_mon_if.hwrite = x_wujian100_open_top.x_pdu_top.x_main_bus_top.dmac0_hmain0_m3_hwrite;

  assign gpio_if.clk = x_wujian100_open_top.x_cpu_top.pad_core_clk;
  assign gpio_if.rst_n = x_wujian100_open_top.x_cpu_top.pad_core_rst_b;
  assign gpio_if.gpio_ddr = x_wujian100_open_top.x_aou_top.gpio_ioctl_porta_ddr[31:0];
  assign gpio_if.gpio_ext_porta = x_wujian100_open_top.ioctl_gpio_ext_porta[31:0];
  assign gpio_if.gpio_pads = {PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
                              PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
                              PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
                              PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
                              PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
                              PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
                              PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
                              PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0};

  assign (weak1, highz0) PAD_USI0_SCLK = ctrl_if.enable_usi_i2c_helper ? 1'b1 : 1'bz;
  assign (weak1, highz0) PAD_USI0_SD0  = ctrl_if.enable_usi_i2c_helper ? 1'b1 : 1'bz;

  initial begin : usi_spi_helper
    wait (ctrl_if.enable_usi_spi_helper == 1'b1);
    @(posedge PAD_MCURST);
    force PAD_USI1_SCLK = PAD_USI0_SCLK;
    force PAD_USI1_NSS  = PAD_USI0_NSS;
    force PAD_USI1_SD0  = PAD_USI0_SD0;
  end

  initial begin : usi_i2c_helper
    wait (ctrl_if.enable_usi_i2c_helper == 1'b1);
    @(posedge PAD_MCURST);
    force PAD_USI1_SCLK = PAD_USI0_SCLK;
    forever begin
      wait (x_wujian100_open_top.usi1_ioctl_sd0_oe_n === 1'b1);
      release PAD_USI0_SD0;
      force PAD_USI1_SD0 = PAD_USI0_SD0;
      wait (x_wujian100_open_top.usi1_ioctl_sd0_oe_n === 1'b0);
      release PAD_USI1_SD0;
      force PAD_USI0_SD0 = PAD_USI1_SD0;
    end
  end

  initial begin : gpio_helper
    wait (ctrl_if.enable_gpio_helper == 1'b1);
    wait (PAD_MCURST);
    wait (x_wujian100_open_top.x_aou_top.x_gpio_sec_top.gpio_porta_ddr[31:0] == 32'h0);
    force {PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
           PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
           PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
           PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
           PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
           PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
           PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
           PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0} = 32'h5555_5555;
    wait (x_wujian100_open_top.x_aou_top.x_gpio_sec_top.gpio_porta_ddr[31:0] == 32'hffff_ffff);
    release {PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
             PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
             PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
             PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
             PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
             PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
             PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
             PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0};
    wait ({PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
           PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
           PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
           PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
           PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
           PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
           PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
           PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0} == 32'h5a5a_5a5a);
    wait (x_wujian100_open_top.x_aou_top.x_gpio_sec_top.gpio_porta_ddr[31:0] == 32'h0);
    force {PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
           PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
           PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
           PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
           PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
           PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
           PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
           PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0} = 32'haaaa_aaaa;
    wait (x_wujian100_open_top.x_aou_top.x_gpio_sec_top.gpio_porta_ddr[31:0] == 32'hffff_ffff);
    release {PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
             PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
             PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
             PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
             PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
             PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
             PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
             PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0};
    wait ({PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
           PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
           PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
           PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
           PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
           PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
           PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
           PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0} == 32'ha5a5_a5a5);
    wait (x_wujian100_open_top.x_aou_top.x_gpio_sec_top.gpio_porta_ddr[31:0] == 32'h0);
    force {PAD_GPIO_31, PAD_GPIO_30, PAD_GPIO_29, PAD_GPIO_28,
           PAD_GPIO_27, PAD_GPIO_26, PAD_GPIO_25, PAD_GPIO_24,
           PAD_GPIO_23, PAD_GPIO_22, PAD_GPIO_21, PAD_GPIO_20,
           PAD_GPIO_19, PAD_GPIO_18, PAD_GPIO_17, PAD_GPIO_16,
           PAD_GPIO_15, PAD_GPIO_14, PAD_GPIO_13, PAD_GPIO_12,
           PAD_GPIO_11, PAD_GPIO_10, PAD_GPIO_9,  PAD_GPIO_8,
           PAD_GPIO_7,  PAD_GPIO_6,  PAD_GPIO_5,  PAD_GPIO_4,
           PAD_GPIO_3,  PAD_GPIO_2,  PAD_GPIO_1,  PAD_GPIO_0} = 32'h1234_5678;
  end

  initial begin : pwm_helper
    bit input_data;
    bit pwm_ch0_out_flag;
    input_data = 1'b0;
    pwm_ch0_out_flag = 1'b0;
    wait (ctrl_if.enable_pwm_helper == 1'b1);
    force PAD_PWM_CH2 = input_data;
    fork
      begin
        wait (pwm_ch0_out_flag == 1'b1);
        forever begin
          @(posedge PAD_PWM_CH0);
          input_data = ~input_data;
        end
      end
      begin
        @(posedge PAD_MCURST);
        wait (PAD_PWM_CH0 === 1'b0);
        wait (PAD_PWM_CH0 === 1'b1);
        repeat (20) @(posedge PAD_PWM_CH0);
        pwm_ch0_out_flag = 1'b1;
      end
    join_none
  end

  initial begin
    uvm_config_db#(virtual wj100_ahb_mon_if)::set(null, "*", "vif", mon_if);
    uvm_config_db#(virtual wj100_ahb_mon_if)::set(null, "*", "dma_vif", dma_mon_if);
    uvm_config_db#(virtual wj100_ctrl_if)::set(null, "*", "ctrl_vif", ctrl_if);
    uvm_config_db#(virtual wj100_gpio_mon_if)::set(null, "*", "gpio_vif", gpio_if);
    uvm_config_db#(virtual wj100_usi_uart_if)::set(null, "*.usi_uart_agent*", "vif", usi_uart_if);
    run_test();
  end

  initial begin
    string dumpfile_name;
    if ($test$plusargs("DUMP_VCD")) begin
      dumpfile_name = "wj100_uvm.vcd";
      if ($value$plusargs("DUMPFILE=%s", dumpfile_name)) begin
        $display("[UVM_TOP] use DUMPFILE=%0s", dumpfile_name);
      end
      else begin
        $display("[UVM_TOP] use default DUMPFILE=%0s", dumpfile_name);
      end
      $dumpfile(dumpfile_name);
      $dumpvars(0, wj100_uvm_top);
    end
  end

endmodule
