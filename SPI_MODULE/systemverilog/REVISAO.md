# Revisão do SPI Verilog original

Base: arquivos em `SPI_MODULE/modules` do commit `e56aed2`. A organização em
FSM, divisor, registradores e contador é um ponto de partida útil. A interface
ready/valid também pode ser aproveitada, desde que sua aceitação seja atômica.

## Defeitos reproduzidos em simulação

Executar `python SPI_MODULE/systemverilog/run_tests.py --legacy` na raiz.
O bench usa os fontes originais sem modificá-los e evita dirigir estímulos
na mesma borda em que o DUT os amostra.

| Prioridade | Evidência | Efeito |
|---|---|---|
| Alta | `spi_fsm.v`: IDLE aceita, mas load só ocorre em CONFIGURE; `spi_master_system.v`: campos vêm de cmd_data | Após aceitar A55A, mudar os dados para 5A5A faz MOSI transmitir 5A5A. O produtor pode mudar os campos após o handshake. |
| Alta | `spi_counter.v`: transfer_done registrado; `spi_fsm.v`: estado TRANSFER só termina no ciclo posterior | Com divisor 1 e 16 bits, o monitor observa 17 subidas e 16 descidas sob CS. A FSM desativa a seleção antes da queda extra. |
| Alta | `spi_fsm.v`: saída padrão cs_enable=hold_cs; `spi_master_system.v`: hold_cs vem diretamente de cmd_data | Alterar hold_cs com cmd_valid=0 seleciona o escravo antes de qualquer comando aceito. |

## Outros problemas encontrados por inspeção

- **Seleção do escravo não capturada:** `slave_id` e `daisy_mode` chegam
  diretamente ao decoder. Mudanças externas podem trocar CS durante a palavra.
- **CPHA=1:** o shift register já expõe o MSB ao carregar, mas desloca na
  primeira borda líder. Assim, o primeiro bit enviado para a amostragem seguinte
  pode ser o segundo bit do dado. Na nova versão, a primeira borda apresenta o MSB.
- **Tamanho variável:** TX sai sempre do bit `WIDTH-1`, mesmo quando `n_bits`
  é menor. Faltava definir se a palavra curta deveria estar alinhada à esquerda
  ou à direita. A versão nova especifica alinhamento à direita.
- **Entradas inválidas:** n_bits=0 não conclui pelo contador; valores maiores
  que o datapath não são rejeitados. Somente cinco bits de n_bits chegam ao contador.
- **Parametrização parcial:** o top tem dados fixos de 16 bits e slave_id de
  dois bits, apesar dos parâmetros genéricos. No decoder, `$clog2(1)-1:0`
  produz um intervalo inadequado para representar uma única seleção.
- **Reset:** o nome `reset` sugere polaridade diferente da real; os módulos
  usam reset síncrono ativo baixo. A versão nova chama o sinal `rst_n`.

## Limitações da verificação antiga

O TB principal dirige comandos em `posedge clk`, criando condições de corrida
com o DUT. O modelo de escravo amostra sempre na subida e desloca sempre na
descida, portanto não verifica os quatro modos. A resposta do teste CPOL=1/CPHA=1
é explicitamente ignorada. Algumas falhas apenas imprimem texto e não causam
código de saída de erro; faltam watchdog e checks de estabilidade sob backpressure.

O README antigo cita scripts e imagens que não estão nesta cópia do módulo, e
descreve a interface de handshake como assíncrona. Ready/valid requer um domínio
de clock comum ou uma ponte CDC explícita.

## Decisões da migração

Preservar o formato de comando e os conceitos do datapath; capturar todos os
campos na aceitação; registrar CS; terminar na última borda traseira; tratar o
primeiro bit de CPHA=1; definir respostas de erro e retenção sob backpressure.
Os blocos foram reunidos inicialmente para tornar essas transições atômicas.

O TB novo verifica o protocolo pelos pinos e reproduz casos que o teste antigo
não cobria. O original é uma referência histórica, não uma implementação
equivalente para comparação automática de todas as saídas, pois contém os
defeitos acima.
