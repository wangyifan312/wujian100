class wj100_soc_monitor extends uvm_component;
  `uvm_component_utils(wj100_soc_monitor)

  virtual wj100_ahb_mon_if vif;
  uvm_analysis_port #(wj100_ahb_txn) ap;

  bit        pending_valid;
  bit [31:0] pending_addr;
  bit [1:0]  pending_htrans;
  bit        pending_write;
  string     vif_key;

  function new(string name = "wj100_soc_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    vif_key = "vif";
    void'(uvm_config_db#(string)::get(this, "", "vif_key", vif_key));
    if (!uvm_config_db#(virtual wj100_ahb_mon_if)::get(this, "", vif_key, vif)) begin
      `uvm_fatal("NOVIF", $sformatf("wj100_soc_monitor cannot get virtual interface key=%s", vif_key))
    end
  endfunction

  task run_phase(uvm_phase phase);
    wj100_ahb_txn txn;

    pending_valid = 1'b0;
    pending_addr = '0;
    pending_htrans = '0;
    pending_write = 1'b0;

    forever begin
      @(posedge vif.clk);

      if (!vif.rst_n) begin
        pending_valid = 1'b0;
        pending_addr = '0;
        pending_htrans = '0;
        pending_write = 1'b0;
        continue;
      end

      if (pending_valid && vif.hready) begin
        txn = wj100_ahb_txn::type_id::create("txn");
        txn.addr = pending_addr;
        txn.data = pending_write ? vif.hwdata : vif.hrdata;
        txn.write = pending_write;
        txn.htrans = pending_htrans;
        txn.sample_time = $time;
        ap.write(txn);
        pending_valid = 1'b0;
      end

      if (vif.hready && vif.htrans[1]) begin
        pending_valid = 1'b1;
        pending_addr = vif.haddr;
        pending_htrans = vif.htrans;
        pending_write = vif.hwrite;
      end
    end
  endtask
endclass
