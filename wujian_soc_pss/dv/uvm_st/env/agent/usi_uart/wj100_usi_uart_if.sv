interface wj100_usi_uart_if (
  inout wire tx_src_pad,
  inout wire rx_sink_pad,
  input wire pad_mcurst
);

  logic loopback_enable = 1'b0;
  event loopback_started_ev;

  task automatic enable_loopback();
    loopback_enable = 1'b1;
  endtask

  function bit is_loopback_enabled();
    return loopback_enable;
  endfunction

  task automatic wait_loopback_started();
    @loopback_started_ev;
  endtask

  initial begin
    wait (loopback_enable == 1'b1);
    @(posedge pad_mcurst);
    force rx_sink_pad = tx_src_pad;
    ->loopback_started_ev;
  end

endinterface
