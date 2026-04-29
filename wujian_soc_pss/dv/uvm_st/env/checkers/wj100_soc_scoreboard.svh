class wj100_soc_scoreboard extends uvm_component;
  `uvm_component_utils(wj100_soc_scoreboard)

  uvm_analysis_imp #(wj100_ahb_txn, wj100_soc_scoreboard) imp;
  uvm_event done_ev;

  wj100_result_e result;
  int unsigned pass_mark_count;
  int unsigned fail_mark_count;

  function new(string name = "wj100_soc_scoreboard", uvm_component parent = null);
    super.new(name, parent);
    imp = new("imp", this);
    done_ev = new("done_ev");
    result = WJ100_RUNNING;
  endfunction

  function void write(wj100_ahb_txn txn);
    if (txn.addr != WJ100_END_MARK_ADDR) begin
      return;
    end

    case (txn.data)
      32'h0000_2002: begin
        pass_mark_count++;
        `uvm_info("SOC_SCB",
                  $sformatf("PASS mark observed (%0d/2)", pass_mark_count),
                  UVM_MEDIUM)
        if ((pass_mark_count >= 2) && (result == WJ100_RUNNING)) begin
          result = WJ100_PASS;
          done_ev.trigger();
        end
      end

      32'h0000_1001: begin
        fail_mark_count++;
        `uvm_error("SOC_SCB",
                   $sformatf("FAIL mark observed (%0d/2)", fail_mark_count))
        if ((fail_mark_count >= 2) && (result == WJ100_RUNNING)) begin
          result = WJ100_FAIL;
          done_ev.trigger();
        end
      end

      default: begin
        $write("%c", txn.data[7:0]);
      end
    endcase
  endfunction
endclass
