# Módulo SPI

A implementação dedicada ao A121 está em [systemverilog](systemverilog/README.md).

| Caminho | Conteúdo |
|---|---|
|  `systemverilog/rtl/` | Controlador A121, restrições SDC e núcleo SPI genérico de referência |
| `systemverilog/tb/` | Testbench procedural do controlador A121 |
| [systemverilog/uvm/](systemverilog/uvm/README.md) | Ambiente UVM, assertions e cobertura funcional |
| [systemverilog/sintese/](systemverilog/sintese/README.md) | Scripts e resultados da síntese lógica no Genus |
| [systemverilog/gate_level/](systemverilog/gate_level/README.md) | Simulação pós-síntese no Xcelium |
| [systemverilog/VERIFICATION_PLAN.md](systemverilog/VERIFICATION_PLAN.md) | Requisitos e matriz de verificação |
| [systemverilog/REVISAO.md](systemverilog/REVISAO.md) | Registro técnico da revisão do projeto original |

Os requisitos e comandos de execução estão nos READMEs de cada fluxo.
