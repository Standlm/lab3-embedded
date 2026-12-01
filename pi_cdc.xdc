# Request synchronizer
set_false_path -to [get_pins {u_pi_cdc/req_sync_reg[0]/D}]

# Run synchronizer
set_false_path -to [get_pins {u_pi_cdc/run_sync_reg[0]/D}]

# Acknowledgment synchronizer
set_false_path -to [get_pins {u_pi_cdc/ack_sync_reg[0]/D}]

# Snapshot data crossing
set_max_delay -datapath_only 20.000 \
    -from [get_cells -hier -filter {NAME =~ *u_pi_cdc/snapshot_trials_reg*}] \
    -to [get_cells -hier -filter {NAME =~ *u_pi_cdc/atrials_reg*}]

set_max_delay -datapath_only 20.000 \
    -from [get_cells -hier -filter {NAME =~ *u_pi_cdc/snapshot_over_reg*}] \
    -to [get_cells -hier -filter {NAME =~ *u_pi_cdc/aover_reg*}]