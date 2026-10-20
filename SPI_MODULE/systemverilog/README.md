# SPI em SystemVerilog para o A121

Para ligar uma FPGA a **um único A121**, use
[rtl/a121_spi_master.sv](rtl/a121_spi_master.sv). Ele expõe um único SS, SPI modo 0
com palavras de 16 bits, ENABLE e o nível sincronizado de INTERRUPT. A versão
genérica de [rtl/spi_master_system_old.sv](rtl/spi_master_system_old.sv) permanece
para estudar a evolução do módulo Verilog original e testar outros modos.
Veja a [revisão do original](REVISAO.md).

O [plano de verificação](VERIFICATION_PLAN.md) relaciona os testes propostos à
especificação do módulo e define os resultados esperados para a próxima etapa.

## Ambiente UVM com assertions

A nova implementação está em [uvm/README.md](uvm/README.md), com driver, monitor,
scoreboard, cobertura funcional e checker SVA para o a121_spi_master.
O guia explica a hierarquia, os casos VP01–VP09 e a geração de dois arquivos
para o EDA Playground. O TB procedural abaixo continua disponível.

**Estado:** os fontes UVM/SVA ainda precisam ser compilados e simulados em uma
ferramenta compatível. O smoke local valida somente as assertions imediatas.

Para sintetizar o módulo no Cadence Genus e comparar bibliotecas e esforços
de potência/timing, veja [sintese/README.md](sintese/README.md).

## Qual testbench e resultado abrir

**Para o módulo A121, use `tb/a121_spi_master_tb.sv` e os resultados `a121_*`.**

| Testbench | Módulo exercitado | Resultados |
|---|---|---|
| `a121_spi_master_tb.sv` | `a121_spi_master.sv`, um A121 | `a121_*.log`, `a121_*.vcd`, `a121_*.vvp` |
| `spi_master_system_tb.sv` | Núcleo genérico em `spi_master_system_old.sv` | `spi_*.log`, `spi_*.vcd`, `spi_*.vvp` |
| `spi_legacy_review_tb.sv` | Verilog original da pasta `modules`, quando disponível | `legacy_review.*`; reproduz defeitos antigos |

Comece por `resultados/a121_2_5.log` para ver PASS/FAIL e por
`resultados/a121_2_5.vcd` para observar os sinais em um visualizador de formas de onda.
O arquivo `.vvp` é o programa compilado para o simulador Icarus, não um relatório
nem um bitstream da FPGA. O `.sv` é o código fonte do testbench.

Os três conjuntos A121 são execuções do **mesmo TB** com parâmetros diferentes:

| Prefixo | `HALF_PERIOD_CYCLES` | `STARTUP_CYCLES` |
|---|---:|---:|
| `a121_1_3` | 1 | 3 |
| `a121_2_5` | 2 | 5 |
| `a121_4_7` | 4 | 7 |

As esperas de partida são reduzidas apenas para simulação. O TB usa `clk=100 MHz`.
Para gerar/atualizar os logs e ondas A121, execute na raiz do repositório:

```powershell
python SPI_MODULE/systemverilog/run_tests.py --waves
```

Nas ondas, comece com `clk`, `rst_n`, `enable_req`, `a121_enable`, `sensor_ready`,
`tx_valid`, `tx_ready`, `tx_data`, `tx_last`, `a121_ss_n`, `a121_sck`,
`a121_mosi`, `a121_miso`, `rx_valid`, `rx_ready` e `rx_data`. Para o teste de IRQ,
acrescente `a121_interrupt` e `irq_level`.

### Comparar os bits do log com as ondas

O TB imprime os bits por padrão. Cada chamada de `transfer()` recebe um
`word_id`: `[TX]` indica a aceitação da palavra, `[BIT]` mostra cada subida de
SCK, `[RX]` compara as palavras completas e `[END]` indica que a resposta foi
consumida. Os tempos são exibidos em **ns**; o tempo de `[BIT]` corresponde à
própria borda, sem o atraso de 1 ns usado pela checagem posterior de MOSI.

Acrescente estes sinais do escopo `a121_spi_master_tb` às ondas:

| Sinal | Como interpretar |
|---|---|
| `monitoring` | 1 durante uma transferência acompanhada pela task |
| `word_id` | Número da palavra nos logs, começando em 1 |
| `bit_index` | Último bit amostrado, de 15 até 0; -1 fora da amostragem |
| `expected_tx`, `synthetic_rx` | Valores esperados de envio e recepção |
| `observed_mosi`, `observed_miso` | Palavra reconstruída dos pinos, bit a bit; X nas posições ainda não amostradas |

Use decimal com sinal para `bit_index`, binário para as palavras observadas
durante o deslocamento e hexadecimal para comparar os valores finais.
Na terceira palavra, por exemplo, `observed_miso` deve terminar em `0x1210`
e coincidir com `rx_data` quando `rx_valid=1`. Esse MISO é gerado pelo TB.
Compare MOSI com `expected_tx`: `tx_data` é invertido propositalmente após
o handshake para verificar que o mestre guardou a palavra aceita.

Os dois testes manuais de aborto/reset são identificados no console e ficam
com `monitoring=0`; seus pinos continuam disponíveis nas ondas, mas não geram
linhas `[BIT]`. Os valores observados permanecem da última palavra monitorada.
Para ocultar apenas as linhas por bit, passe `+quiet_bits` ao `vvp`.
Para gerar o VCD ao executar diretamente o simulador, passe `+waves`;
o script `run_tests.py --waves` já faz isso para cada configuração.

## Interface dedicada ao A121

| Sinal | Função |
|---|---|
| `enable_req` | Pedido para habilitar o sensor; baixar aborta a transação e libera SS |
| `a121_enable` | Saída física ENABLE registrada |
| `sensor_ready` | ENABLE alto e espera de partida concluída |
| `a121_interrupt` | Entrada física INTERRUPT |
| `irq_level` | Nível de interrupção após sincronização de dois estágios, válido quando `sensor_ready=1` |
| `tx_valid`, `tx_ready`, `tx_data[15:0]` | Handshake de uma palavra SPI; capturada em `posedge clk` com valid e ready altos |
| `tx_last` | 0 mantém SS baixo após a palavra; 1 libera SS após a palavra |
| `rx_valid`, `rx_ready`, `rx_data[15:0]` | Resposta full duplex, estável até ser consumida |
| `a121_ss_n`, `a121_sck`, `a121_mosi`, `a121_miso` | Pinos SPI físicos; SS ativo baixo |

O mestre envia o bit 15 primeiro, amostra MISO nas subidas de SCK e altera MOSI
nas descidas. Há apenas uma palavra pendente. Todos os handshakes são síncronos
a `clk`; uma fonte em outro domínio precisa de CDC. `rst_n` é reset síncrono
ativo baixo. Reset ou `enable_req=0` interrompem a palavra/resposta atual e
liberam SS, sem produzir resposta de conclusão.

`HALF_PERIOD_CYCLES` determina `f_SCK = f_clk/(2*HALF_PERIOD_CYCLES)`.
O padrão é 4; com `clk=50 MHz`, SCK será 6,25 MHz. `STARTUP_CYCLES` vale 100000
por padrão, equivalentes a 2 ms somente com `clk=50 MHz`. Ajuste ambos aos
valores reais da sua FPGA e confira o timing elétrico do A121. O HDL bloqueia
SPI até a espera de partida terminar. Após baixar ENABLE, o controlador acima
deste módulo também deve respeitar o intervalo antes de habilitar de novo;
o port XM125 espera 2 ms depois de desabilitar.

`irq_level` é um **nível**, não um pulso de conclusão de medida. O controlador
deve iniciar a ação desejada, esperar a indicação com timeout e consultar/ler
os eventos pertinentes. O pino INTERRUPT pode estar em alta impedância durante
a partida; a saída sincronizada só é exposta após `sensor_ready`.

### Exemplo de leitura do ID

Com `enable_req=1`, aguarde `sensor_ready`. Envie e consuma as respostas das
três palavras, mantendo SS baixo até o fim:

| Palavra TX | `tx_last` | Palavra RX |
|---|---:|---|
| `16'h3000` | 0 | Descartar |
| `16'h0000` | 0 | Descartar |
| `16'h0000` | 1 | ID: verificar `(rx_data & 16'hFFF0) == 16'h1210` |

Este comando foi recuperado do SDK local v1.13.0. O testbench simula uma
resposta `16'h1210`; isso confirma as 48 bordas de subida, 48 de descida e um
intervalo contínuo de SS, sem constituir teste no A121 real. Veja
[tb/a121_spi_master_tb.sv](tb/a121_spi_master_tb.sv) e o
[protocolo recuperado](../../xm125/analysis/a121_systemverilog/PROTOCOLO.md).

O mestre transfere palavras. O bloco superior ainda precisa construir os
comandos, controlar a calibração e carga do programa, aguardar IRQ com timeout,
ler buffers e interpretar os dados. Por enquanto não há uma sequência de
inicialização completa e validada em bancada.

## Núcleo SPI genérico

Esta versão evolui o SPI Verilog de `../modules` para uma interface síncrona
verificável, preservando o formato de comando de 40 bits, os quatro modos SPI,
MSB primeiro, seleção de escravo e a possibilidade de manter CS entre palavras.
O original permanece como referência.

O RTL usa `logic`, `always_ff` e uma FSM enumerada. Configuração, divisor,
contagem, seleção e serialização foram reunidos em um núcleo para que a captura
do comando e o término da última borda ocorram atomicamente. É uma refatoração
funcional da arquitetura original, não apenas troca da extensão `.v` por `.sv`.

## Arquivos

| Arquivo | Função |
|---|---|
| [rtl/a121_spi_master.sv](rtl/a121_spi_master.sv) | Núcleo dedicado a um A121 |
| [tb/a121_spi_master_tb.sv](tb/a121_spi_master_tb.sv) | Teste físico do núcleo A121, inclusive ENABLE e INTERRUPT |
| [rtl/spi_master_system_old.sv](rtl/spi_master_system_old.sv) | Núcleo genérico, mestre full duplex |
| [tb/spi_master_system_tb.sv](tb/spi_master_system_tb.sv) | Periférico comportamental e scoreboard pelos pinos |
| [tb/spi_legacy_review_tb.sv](tb/spi_legacy_review_tb.sv) | Reprodução de três defeitos do original |
| [run_tests.py](run_tests.py) | Compilação e regressão Icarus Verilog |

## Contrato da interface genérica

Todos os sinais de comando/resposta pertencem ao domínio `clk`. O handshake
**não é uma interface assíncrona**: um produtor de outro domínio exige uma ponte
CDC. `rst_n` é reset síncrono ativo baixo; no original, esse sinal se chama `reset`.

- Comando aceito na subida de `clk` com `cmd_valid && cmd_ready`.
- Todos os campos são capturados nessa borda. Depois disso, `cmd_data` pode mudar.
- O produtor deve manter `cmd_valid` e seus dados até a aceitação.
- Há uma palavra pendente por vez. A resposta é consumida na subida com
  `rsp_valid && rsp_ready`; enquanto `rsp_ready=0`, dados e erro permanecem estáveis.
- Não há aceitação simultânea com a retirada de uma resposta: `cmd_ready` volta
  no ciclo seguinte. Pausas entre palavras são permitidas, inclusive com CS baixo.
- Reset aborta uma transferência ou resposta pendente e libera todos os CS.
  Não gera resposta de conclusão. O controlador superior deve recuperar o sensor.

| Bits de `cmd_data` | Significado |
|---|---|
| 15:0 | TX; os `n_bits` bits inferiores são enviados, do mais significativo ao menos significativo |
| 23:16 | `n_bits`, de 1 a `MAX_BITS` |
| 31:24 | Ciclos de `clk` por meio período de SCK; zero equivale a um |
| 32 | CPHA |
| 33 | CPOL |
| 35:34 | Escravo selecionado |
| 36 | Daisy: usa CS0; o encadeamento físico é externo |
| 37 | `hold_cs`: manter CS baixo depois desta palavra |
| 39:38 | Reservados, enviar zero |

`rsp_data` contém os bits recebidos alinhados à direita e zeros acima de `n_bits`.
`rsp_error=0` significa transporte concluído; **não** significa que o A121
reconheceu o comando ou que está calibrado. `rsp_error=1` indica comando inválido:
comprimento, escravo, bits reservados ou mudança de configuração durante CS mantido.
Neste caso a resposta é zero e os pinos não mudam.

Durante CS mantido, modo, divisor efetivo, topologia e escravo devem permanecer
iguais. O tamanho da palavra pode mudar. Um comando inválido mantém a sessão
anterior selecionada: envie uma palavra válida com `hold_cs=0` para finalizar,
ou aplique reset para abortar. Não existe timeout automático dessa sessão.

Os limites reais da interface são `N_SLAVES=1..4` e `MAX_BITS=1..16`.
Parâmetros fora desses intervalos geram erro em simulação.

## Temporização da interface genérica

`f_SCK = f_clk / (2 * max(clk_div, 1))`.

O core mantém pelo menos um meio período entre ativar CS e a primeira borda e
entre a última borda e liberar CS. CPOL muda com CS inativo. No modo CPHA=0,
o primeiro bit MOSI fica pronto antes da primeira borda; no CPHA=1, é colocado
na primeira borda de deslocamento. Não existe clock interno derivado: todos os
registradores usam `clk`, e SCK é uma saída registrada.

MISO é amostrado no ciclo que produz a borda de amostragem de SCK. A simulação
comprova comportamento lógico, não fechamento de timing na FPGA. Será necessário
definir a placa, `clk`, níveis elétricos e restrições de entrada/saída, considerando
atrasos de SCK, MISO, placa e sensor. Um sincronizador de dois flip-flops inserido
sem compensar a latência pode deslocar os bits; IRQ será tratado separadamente.

## Uso do núcleo genérico com A121

Configuração inicial: `N_SLAVES=1`, `MAX_BITS=16`, modo 0 e palavras de 16 bits.
O divisor depende do clock da FPGA e deve respeitar o limite/timing do A121.

Para o teste de identificação recuperado do SDK v1.13.0:

| Palavra | MOSI | hold_cs | Uso de MISO |
|---|---|---|---|
| 0 | 0x3000 | 1 | Descartar |
| 1 | 0x0000 | 1 | Descartar |
| 2 | 0x0000 | 0 | ID; verificar `(ID & 0xFFF0) == 0x1210` |

Consumir cada resposta antes de enviar a próxima palavra. CS permanece baixo
durante as pausas. O TB verifica esse formato com uma resposta **sintética** 0x1210:
ele não demonstra comunicação com hardware real nem emula a execução do sensor.
O mecanismo SPI e suas pendências estão no
[protocolo recuperado](../../xm125/analysis/a121_systemverilog/PROTOCOLO.md).

No núcleo dedicado, ENABLE, espera de partida e sincronização de IRQ já estão
implementados. A composição das transações, os timeouts e a interpretação das
respostas pertencem à camada superior nos dois casos.

## Executar a verificação

Na raiz do repositório, com Python e Icarus Verilog (`iverilog`, `vvp`) no PATH:

```powershell
python SPI_MODULE/systemverilog/run_tests.py
python SPI_MODULE/systemverilog/run_tests.py --waves
python SPI_MODULE/systemverilog/run_tests.py --generic
```

Por padrão, o script executa somente o TB do A121. `--generic` inclui o núcleo
genérico. `--legacy` é opcional e exige os fontes Verilog originais em `SPI_MODULE/modules`;
se a pasta foi removida, esse teste histórico não está disponível.
`--waves` salva VCDs individuais. Saídas ficam em `resultados/`,
já ignorado pelo `.gitignore`. Falhas usam `$fatal`, timeout global e código de
saída diferente de zero; não dependem de leitura manual do console.

O TB usa estímulos determinísticos, dados pseudoaleatórios de semente fixa,
comparação de MOSI/MISO, contagem de bordas e checks temporais nos pinos, sem
acessar registradores internos do DUT. Não usa UVM nem exige suporte a SVA
concorrente: as verificações são procedurais, compatíveis com Icarus.

Cobertura do núcleo genérico (`--generic`):

- todos os modos e comprimentos suportados, divisores 0, 1, 2, 3, 7 e 255;
- captura no handshake e alteração imediata dos campos externos;
- resposta com consumidor já pronto e sob backpressure;
- bloqueio de comandos enquanto ocupado, número exato de bordas e ordem MSB;
- CS contínuo entre palavras, tempos de setup/hold e seleção de escravo;
- roteamento daisy por CS0 (não um modelo completo de cadeia de periféricos);
- comandos inválidos em repouso e durante sessão com CS mantido;
- reset durante transferência, resposta pendente e sessão mantida;
- formato SPI de leitura do ID do A121, com 48 ciclos de SCK;
- parâmetros `(N_SLAVES, MAX_BITS)` = `(4,16)`, `(1,16)`, `(3,8)`, `(1,1)`.

O TB dedicado também verifica espera de ENABLE, sincronização de INTERRUPT,
leitura do ID, SS contínuo, MISO/MOSI, backpressure, desabilitação e reset.
Executa com `HALF_PERIOD_CYCLES` 1, 2 e 4 e esperas de partida parametrizadas.

Não foram executados síntese, análise estática de timing, prova formal ou teste
na FPGA. Os contadores de cenários do TB não equivalem a cobertura estrutural.
