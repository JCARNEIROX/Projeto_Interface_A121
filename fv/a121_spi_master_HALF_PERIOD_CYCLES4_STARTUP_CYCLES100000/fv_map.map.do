
//input ports
add mapped point clk clk -type PI PI
add mapped point rst_n rst_n -type PI PI
add mapped point enable_req enable_req -type PI PI
add mapped point a121_miso a121_miso -type PI PI
add mapped point a121_interrupt a121_interrupt -type PI PI
add mapped point tx_valid tx_valid -type PI PI
add mapped point tx_data[15] tx_data[15] -type PI PI
add mapped point tx_data[14] tx_data[14] -type PI PI
add mapped point tx_data[13] tx_data[13] -type PI PI
add mapped point tx_data[12] tx_data[12] -type PI PI
add mapped point tx_data[11] tx_data[11] -type PI PI
add mapped point tx_data[10] tx_data[10] -type PI PI
add mapped point tx_data[9] tx_data[9] -type PI PI
add mapped point tx_data[8] tx_data[8] -type PI PI
add mapped point tx_data[7] tx_data[7] -type PI PI
add mapped point tx_data[6] tx_data[6] -type PI PI
add mapped point tx_data[5] tx_data[5] -type PI PI
add mapped point tx_data[4] tx_data[4] -type PI PI
add mapped point tx_data[3] tx_data[3] -type PI PI
add mapped point tx_data[2] tx_data[2] -type PI PI
add mapped point tx_data[1] tx_data[1] -type PI PI
add mapped point tx_data[0] tx_data[0] -type PI PI
add mapped point tx_last tx_last -type PI PI
add mapped point rx_ready rx_ready -type PI PI

//output ports
add mapped point rx_data[15] rx_data[15] -type PO PO
add mapped point rx_data[14] rx_data[14] -type PO PO
add mapped point rx_data[13] rx_data[13] -type PO PO
add mapped point rx_data[12] rx_data[12] -type PO PO
add mapped point rx_data[11] rx_data[11] -type PO PO
add mapped point rx_data[10] rx_data[10] -type PO PO
add mapped point rx_data[9] rx_data[9] -type PO PO
add mapped point rx_data[8] rx_data[8] -type PO PO
add mapped point rx_data[7] rx_data[7] -type PO PO
add mapped point rx_data[6] rx_data[6] -type PO PO
add mapped point rx_data[5] rx_data[5] -type PO PO
add mapped point rx_data[4] rx_data[4] -type PO PO
add mapped point rx_data[3] rx_data[3] -type PO PO
add mapped point rx_data[2] rx_data[2] -type PO PO
add mapped point rx_data[1] rx_data[1] -type PO PO
add mapped point rx_data[0] rx_data[0] -type PO PO
add mapped point a121_mosi a121_mosi -type PO PO
add mapped point a121_enable a121_enable -type PO PO
add mapped point irq_level irq_level -type PO PO
add mapped point sensor_ready sensor_ready -type PO PO
add mapped point tx_ready tx_ready -type PO PO
add mapped point rx_valid rx_valid -type PO PO
add mapped point a121_ss_n a121_ss_n -type PO PO
add mapped point a121_sck a121_sck -type PO PO

//inout ports




//Sequential Pins
add mapped point state[0]/q state_reg[0]/Q -type DFF DFF
add mapped point state[1]/q state_reg[1]/Q -type DFF DFF
add mapped point state[2]/q state_reg[2]/Q -type DFF DFF
add mapped point bit_index[0]/q bit_index_reg[0]/Q -type DFF DFF
add mapped point bit_index[1]/q bit_index_reg[1]/Q -type DFF DFF
add mapped point bit_index[3]/q bit_index_reg[3]/Q -type DFF DFF
add mapped point bit_index[2]/q bit_index_reg[2]/Q -type DFF DFF
add mapped point rx_shift[1]/q rx_shift_reg[1]/Q -type DFF DFF
add mapped point rx_shift[2]/q rx_shift_reg[2]/Q -type DFF DFF
add mapped point rx_shift[3]/q rx_shift_reg[3]/Q -type DFF DFF
add mapped point rx_shift[0]/q rx_shift_reg[0]/Q -type DFF DFF
add mapped point rx_shift[5]/q rx_shift_reg[5]/Q -type DFF DFF
add mapped point rx_shift[6]/q rx_shift_reg[6]/Q -type DFF DFF
add mapped point rx_shift[15]/q rx_shift_reg[15]/Q -type DFF DFF
add mapped point rx_shift[4]/q rx_shift_reg[4]/Q -type DFF DFF
add mapped point rx_shift[8]/q rx_shift_reg[8]/Q -type DFF DFF
add mapped point rx_shift[9]/q rx_shift_reg[9]/Q -type DFF DFF
add mapped point rx_shift[10]/q rx_shift_reg[10]/Q -type DFF DFF
add mapped point rx_shift[7]/q rx_shift_reg[7]/Q -type DFF DFF
add mapped point rx_shift[12]/q rx_shift_reg[12]/Q -type DFF DFF
add mapped point rx_shift[13]/q rx_shift_reg[13]/Q -type DFF DFF
add mapped point rx_shift[14]/q rx_shift_reg[14]/Q -type DFF DFF
add mapped point rx_shift[11]/q rx_shift_reg[11]/Q -type DFF DFF
add mapped point last_word/q last_word_reg/Q -type DFF DFF
add mapped point tx_word[0]/q tx_word_reg[0]/Q -type DFF DFF
add mapped point tx_word[1]/q tx_word_reg[1]/Q -type DFF DFF
add mapped point tx_word[2]/q tx_word_reg[2]/Q -type DFF DFF
add mapped point tx_word[3]/q tx_word_reg[3]/Q -type DFF DFF
add mapped point tx_word[4]/q tx_word_reg[4]/Q -type DFF DFF
add mapped point tx_word[5]/q tx_word_reg[5]/Q -type DFF DFF
add mapped point tx_word[6]/q tx_word_reg[6]/Q -type DFF DFF
add mapped point tx_word[7]/q tx_word_reg[7]/Q -type DFF DFF
add mapped point tx_word[8]/q tx_word_reg[8]/Q -type DFF DFF
add mapped point tx_word[10]/q tx_word_reg[10]/Q -type DFF DFF
add mapped point tx_word[11]/q tx_word_reg[11]/Q -type DFF DFF
add mapped point tx_word[12]/q tx_word_reg[12]/Q -type DFF DFF
add mapped point tx_word[14]/q tx_word_reg[14]/Q -type DFF DFF
add mapped point tx_word[15]/q tx_word_reg[15]/Q -type DFF DFF
add mapped point tx_word[13]/q tx_word_reg[13]/Q -type DFF DFF
add mapped point tx_word[9]/q tx_word_reg[9]/Q -type DFF DFF
add mapped point startup_left[14]/q startup_left_reg[14]/Q -type DFF DFF
add mapped point startup_left[3]/q startup_left_reg[3]/Q -type DFF DFF
add mapped point startup_left[12]/q startup_left_reg[12]/Q -type DFF DFF
add mapped point startup_left[6]/q startup_left_reg[6]/Q -type DFF DFF
add mapped point startup_left[13]/q startup_left_reg[13]/Q -type DFF DFF
add mapped point startup_left[1]/q startup_left_reg[1]/Q -type DFF DFF
add mapped point startup_left[2]/q startup_left_reg[2]/Q -type DFF DFF
add mapped point startup_left[4]/q startup_left_reg[4]/Q -type DFF DFF
add mapped point startup_left[8]/q startup_left_reg[8]/Q -type DFF DFF
add mapped point startup_left[11]/q startup_left_reg[11]/Q -type DFF DFF
add mapped point startup_left[0]/q startup_left_reg[0]/Q -type DFF DFF
add mapped point startup_left[10]/q startup_left_reg[10]/Q -type DFF DFF
add mapped point startup_left[7]/q startup_left_reg[7]/Q -type DFF DFF
add mapped point startup_left[5]/q startup_left_reg[5]/Q -type DFF DFF
add mapped point startup_left[9]/q startup_left_reg[9]/Q -type DFF DFF
add mapped point startup_left[15]/q startup_left_reg[15]/Q -type DFF DFF
add mapped point startup_left[16]/q startup_left_reg[16]/Q -type DFF DFF
add mapped point a121_mosi/q a121_mosi_reg/Q -type DFF DFF
add mapped point rx_data[3]/q rx_data_reg[3]/Q -type DFF DFF
add mapped point rx_data[0]/q rx_data_reg[0]/Q -type DFF DFF
add mapped point rx_data[5]/q rx_data_reg[5]/Q -type DFF DFF
add mapped point rx_data[6]/q rx_data_reg[6]/Q -type DFF DFF
add mapped point rx_data[4]/q rx_data_reg[4]/Q -type DFF DFF
add mapped point rx_data[2]/q rx_data_reg[2]/Q -type DFF DFF
add mapped point rx_data[1]/q rx_data_reg[1]/Q -type DFF DFF
add mapped point rx_data[12]/q rx_data_reg[12]/Q -type DFF DFF
add mapped point rx_data[11]/q rx_data_reg[11]/Q -type DFF DFF
add mapped point rx_data[9]/q rx_data_reg[9]/Q -type DFF DFF
add mapped point rx_data[8]/q rx_data_reg[8]/Q -type DFF DFF
add mapped point rx_data[14]/q rx_data_reg[14]/Q -type DFF DFF
add mapped point rx_data[10]/q rx_data_reg[10]/Q -type DFF DFF
add mapped point rx_data[15]/q rx_data_reg[15]/Q -type DFF DFF
add mapped point rx_data[7]/q rx_data_reg[7]/Q -type DFF DFF
add mapped point rx_data[13]/q rx_data_reg[13]/Q -type DFF DFF
add mapped point half_left[1]/q half_left_reg[1]/Q -type DFF DFF
add mapped point half_left[0]/q half_left_reg[0]/Q -type DFF DFF
add mapped point a121_sck/q a121_sck_reg/Q -type DFF DFF
add mapped point a121_ss_n/q a121_ss_n_reg/Q -type DFF DFF
add mapped point irq_sync/q irq_sync_reg/Q -type DFF DFF
add mapped point irq_meta/q irq_meta_reg/Q -type DFF DFF
add mapped point a121_enable/q a121_enable_reg/Q -type DFF DFF



//Black Boxes



//Empty Modules as Blackboxes
