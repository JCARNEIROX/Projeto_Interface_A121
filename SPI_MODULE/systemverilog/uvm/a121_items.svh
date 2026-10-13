// Cada item descreve uma acao do controlador e/ou uma resposta sintetica SPI.
typedef enum {RESET, POWER_ON, WORD, IRQ, ABORT_CASE} a121_op_t;
typedef enum {NO_ABORT, AT_STARTUP, MID_WORD, AT_RESPONSE, HELD_SS} a121_abort_t;
typedef enum {ACCEPTED, COMPLETED, CONSUMED, CANCELLED} a121_event_t;

class a121_item extends uvm_sequence_item;
    `uvm_object_utils(a121_item)
    rand bit [15:0] tx, slave_rx;
    rand bit last;
    rand int unsigned stall_cycles;
    constraint c_stall { stall_cycles inside {[0:8]}; }
    a121_op_t op = WORD;
    a121_abort_t abort_at = NO_ABORT;
    bit early_ready = 0, use_reset = 0, irq_value = 0, offer_next = 0;
    function new(string name="a121_item"); super.new(name); endfunction
endclass

// Somente valores observados na interface; nenhum estado interno do DUT.
class a121_observation extends uvm_sequence_item;
    `uvm_object_utils(a121_observation)
    a121_event_t kind;
    logic [15:0] tx, mosi, miso, rx;
    logic last, ss_n;
    int unsigned word_id, rises, falls, stalls;
    function new(string name="a121_observation"); super.new(name); endfunction
endclass
