# Interface SPI para o sensor A121

Projeto de um controlador SPI em SystemVerilog para comunicação com um sensor
Acconeer A121, com verificação RTL/UVM, síntese lógica e simulação pós-síntese.

- [SPI_MODULE](SPI_MODULE/README.md): organização dos fontes e fluxos.
- [SystemVerilog](SPI_MODULE/systemverilog/README.md): interface do módulo e simulação RTL.
- [Plano de verificação](SPI_MODULE/systemverilog/VERIFICATION_PLAN.md): cenários e critérios de aprovação.
- [UVM](SPI_MODULE/systemverilog/uvm/README.md): ambiente, assertions e cobertura.
- [Síntese](SPI_MODULE/systemverilog/sintese/README.md): matriz de configurações no Genus.
- [Gate level](SPI_MODULE/systemverilog/gate_level/README.md): simulação da netlist no Xcelium.

Os arquivos PDF na raiz são documentos de referência do sensor. O controlador
implementa o transporte SPI e os sinais ENABLE/INTERRUPT; a sequência completa
de configuração, calibração e aquisição do radar pertence ao controlador superior.
