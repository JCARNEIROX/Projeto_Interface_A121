# Ambiente UVM + assertions — a121_spi_master

Este ambiente verifica o **a121_spi_master** do plano VP01–VP09: uma interface
SPI modo 0, palavras de 16 bits, um SS, ENABLE e INTERRUPT. A versão genérica
spi_master_system_old.sv não é instanciada neste ambiente.
O TB procedural existente permanece disponível para comparação.

**Estado em 13/10/2026:** fontes UVM/SVA escritos, ainda não compilados nem
simulados em um simulador com suporte completo. Localmente foram executados
somente o TB original e o smoke das assertions imediatas, com Icarus.
Não interpretar esses resultados como aprovação do ambiente UVM ou fechamento
do plano. O MISO é sintético: não se simula firmware, calibração ou medição do radar.

## Organização

~~~text
a121_uvm_top
  +-- bus: a121_spi_if <----------------------+
  +-- dut: a121_spi_master                   |
  +-- checks: a121_spi_assertions             |
  +-- uvm_test_top                           |
        +-- env                             |
              +-- agent                     |
              |     +-- sequencer -> driver-+
              |     +-- monitor <-----------+
              +-- scoreboard <- monitor.ap
~~~

| Arquivo | Responsabilidade |
|---|---|
| a121_spi_if.sv | Reúne os sinais físicos e os handshakes do controlador |
| a121_items.svh | Define ações de estímulo e observações publicadas pelo monitor |
| a121_driver.svh | Aplica TX, reset, ENABLE, IRQ, rx_ready e resposta sintética MISO |
| a121_monitor.svh | Observa comandos aceitos, bits SPI, respostas, consumo e cancelamento |
| a121_scoreboard.svh | Compara TX aceito com MOSI e MISO observado com rx_data; conta palavras e coleta cobertura |
| a121_env.svh | Conecta sequencer, driver, monitor e scoreboard |
| a121_test.svh | Sequência dirigida VP01–VP09, 24 palavras randomizadas e teste UVM |
| a121_uvm_pkg.sv | Importa UVM e inclui as classes na ordem correta |
| a121_spi_assertions.sv | Propriedades SVA e assertions imediatas de temporização |
| a121_uvm_top.sv | Instancia DUT/interface/checker, gera clock e inicia UVM |
| files.f | Ordem dos fontes; a biblioteca UVM deve estar disponível antes do pacote |

Para manter a primeira versão simples, um único agent ativo controla tanto a
entrada do controlador quanto o escravo sintético. O monitor é independente:
ele não usa a palavra esperada do driver nem os registradores internos do DUT.

O driver altera entradas síncronas na descida de clk. O monitor observa
handshakes na subida, antes das atualizações NBA, e os pinos registrados 1 ps
depois. MISO começa pelo bit 15; os bits seguintes são preparados na descida de
clk que sucede a descida de SCK. Com os divisores inteiros suportados, ficam
estáveis antes da próxima subida de SCK. IRQ muda 3 ns após uma descida de clk.

## O que o scoreboard compara

1. Guarda tx_data e tx_last realmente aceitos com tx_valid && tx_ready.
2. Reconstrói MOSI e MISO nas subidas de SCK.
3. Ao observar rx_valid, exige MOSI igual ao TX aceito, rx_data igual ao MISO
   observado, 16 subidas/16 descidas e SS coerente com o tx_last guardado.
4. Ao observar rx_valid && rx_ready, conta o consumo e coleta cobertura.
5. Reset/desabilitação descartam a palavra pendente. No final, exige
   aceitas = consumidas + canceladas e nenhuma palavra pendente.

Os objetos enviados pela analysis_port são novos a cada evento; o monitor não
altera uma observação já entregue ao scoreboard. X/Z nos dados geram erro.

## Assertions

As propriedades ficam em um módulo separado, instanciado ao lado do DUT:
não é necessário inserir código de verificação no RTL nem usar bind nesta versão.
Falhas chamam uvm_report_error e entram no resultado UVM.

| Identificador | Regra |
|---|---|
| ap_reset | Reset/desabilitação colocam as saídas em repouso após a borda síncrona |
| ap_mask | Sem sensor_ready, TX/RX e irq_level ficam bloqueados |
| ap_startup | sensor_ready respeita exatamente STARTUP_CYCLES após ENABLE |
| ap_exclusion / ap_accept_busy | Não aceitar nova palavra enquanto ocupado ou com resposta pendente |
| ap_idle_clock | SCK baixo com SS inativo ou resposta disponível |
| ap_rx_hold | Resposta e SS estáveis enquanto o consumidor não está pronto |
| ap_consume | Retirar rx_valid depois do handshake RX |
| ap_completion | Palavra aceita produz resposta dentro do limite, salvo cancelamento |
| ap_irq | IRQ acompanha a amostragem em dois estágios após a partida |
| ap_known | Saídas não contêm X/Z durante a operação |
| PIN_SETUP / PIN_HOLD / PIN_PERIOD | Setup/hold de SS e meio período de SCK |
| PIN_SS / PIN_MOSI | Clock com SS ativo e mudança de MOSI na preparação/descida |

Exemplo de contrato: se rx_valid=1 e rx_ready=0 em uma subida de clk,
na próxima subida rx_valid continua em 1 e rx_data permanece igual. A propriedade
ap_rx_hold verifica isso com implicação não sobreposta (|=>) e $stable.
Reset ou desabilitação cancelam essa obrigação, conforme o plano.

cp_transfer e cp_backpressure são cover properties para registrar execução de
transferência e retenção por cinco ciclos. Ausência de falhas SVA não basta:
inspecione também cobertura e ocorrências não vacuosas no simulador.

## Sequência e relação com o plano

| Plano | Estímulo implementado no UVM |
|---|---|
| VP01 | Reset por três ciclos e repouso desabilitado |
| VP02 | Pedido TX antes de terminar a partida; IRQ alto durante a partida |
| VP03 | Checks em todas as palavras; repetir configuração com divisores 1, 3 e 4 |
| VP04 | Seis padrões do plano em TX e MISO, mais palavras randomizadas independentes |
| VP05 | Campos invertidos após aceite; segundo comando mantido válido enquanto ocupado |
| VP06 | rx_ready antecipado e resposta retida por cinco ciclos |
| VP07 | 3000/0000/0000, last=0/0/1, MISO final 1210 e pausas nas respostas |
| VP08 | IRQ alto/baixo durante repouso e mascaramento durante partida |
| VP09 | Oito combinações: reset/ENABLE em partida, palavra, resposta e SS mantido; recuperação após cada caso |

Esses são **estímulos escritos**, não resultados de execução UVM.
O covergroup contabiliza padrões TX/RX, last, retenção de resposta e o cruzamento
last x retenção. Ele não equivale a cobertura total de VP01–VP09, cobertura
estrutural ou prova formal. Casos de aborto são identificados por VP09_CASE no log.

A configuração padrão é clk=50 MHz, HALF_PERIOD_CYCLES=4 e STARTUP_CYCLES=5.
Para a regressão completa de parâmetros, executar as seis combinações de
HALF_PERIOD_CYCLES em {1,3,4} e STARTUP_CYCLES em {1,5}. Repetir com sementes
registradas e arquivar log, ondas e cobertura por execução.

## Executar no EDA Playground

Na raiz do repositório:

~~~powershell
python SPI_MODULE/systemverilog/uvm/prepare_playground.py
~~~

Isso gera, sem enviar nada à internet:

- ../resultados/eda_uvm/design.sv: RTL para o painel Design.
- ../resultados/eda_uvm/testbench.sv: interface, pacote, classes, checker e top
  em um único arquivo para o painel Testbench. Apenas uvm_macros.svh continua
  como include externo, fornecido pela biblioteca UVM.

Use SystemVerilog e selecione UVM 1.2 e um simulador com suporte a classes,
randomização, covergroups e SVA concorrente, por exemplo Riviera-PRO ou Questa
quando disponível na sua conta. O top é a121_uvm_top.
Nas Run Options acrescente:

~~~text
+UVM_VERBOSITY=UVM_HIGH +waves
~~~

UVM_HIGH mostra cada bit no log. UVM_MEDIUM mostra as palavras e o resumo.
+waves produz a121_uvm.vcd; habilite a abertura do visualizador de ondas.
Inspecione a121_uvm_top.bus: clk, SS, SCK, MOSI, MISO, TX/RX e ENABLE/IRQ.
As mensagens UVM incluem o instante da observação e os logs BIT incluem word/bit.
Não defina A121_NO_SVA ou A121_CHECKER_STANDALONE na execução UVM.

Para gerar outra configuração:

~~~powershell
python SPI_MODULE/systemverilog/uvm/prepare_playground.py --half 1 --startup 1
~~~

O script sobrescreve somente os dois arquivos gerados em resultados/eda_uvm.
Regenere depois de alterar os fontes. Para simuladores locais compatíveis,
compile a biblioteca UVM, depois use files.f a partir desta pasta e execute
a121_uvm_top. As opções de biblioteca, sementes e exportação de cobertura são
específicas do simulador escolhido.

Procure UVM_ERROR=0, UVM_FATAL=0 e A121_UVM_PASS no relatório. Erros no monitor,
scoreboard ou checker produzem A121_UVM_FAIL. Timeout ou falha de compilação
também são falhas; não aprove um log apenas pela ausência de mensagens de erro.

## Validação disponível nesta máquina

~~~powershell
python SPI_MODULE/systemverilog/run_tests.py
python SPI_MODULE/systemverilog/uvm/run_checker_smoke.py
~~~

O segundo comando compila o TB procedural com o checker e executa:

- checks imediatos em (half,startup) = (1,1), (3,5), (4,5);
- controle negativo: meio período esperado propositalmente errado, que deve falhar.

Esses testes passaram em 13/10/2026, e o controle negativo foi detectado.
Logs ficam em ../resultados/uvm_checker. O script define A121_NO_SVA e
A121_CHECKER_STANDALONE **somente nesse smoke**. Portanto ele não compila as
classes UVM, não executa covergroups e não valida as propriedades concorrentes.
A regressão original também passou nas três configurações existentes.

Próxima validação necessária: compilar e executar os fontes UVM/SVA em um
simulador compatível, revisar os relatórios de assertions e cobertura, executar
a matriz de parâmetros e registrar os resultados no plano. Esta etapa permanece
pendente; não há resultado UVM aprovado nesta entrega.

## Referências

- [Accellera: UVM 1.2 User's Guide](https://www.accellera.org/images/downloads/standards/uvm/uvm_users_guide_1.2.pdf)
  — responsabilidades de driver, monitor, agent e scoreboard.
- [EDA Playground: configurações](https://github.com/edaplayground/eda-playground/blob/master/docs/settings.rst)
  e [opções de compilação/execução](https://github.com/edaplayground/eda-playground/blob/master/docs/compile_run_options.rst).
- [Icarus: opções de assertions](https://github.com/steveicarus/iverilog/blob/master/Documentation/usage/command_line_flags.rst).
