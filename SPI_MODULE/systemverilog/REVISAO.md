# Revisão técnica do SPI original

Registro da revisão dos fontes Verilog de `SPI_MODULE/modules`, disponíveis
no histórico do commit `e56aed2`. A pasta original e os testbenches históricos
não estão presentes nesta cópia. O núcleo genérico de referência permanece em
[rtl/spi_master_system_old.sv](rtl/spi_master_system_old.sv), e a implementação
dedicada está em [rtl/a121_spi_master.sv](rtl/a121_spi_master.sv).

## Defeitos registrados na revisão

| Problema | Efeito observado |
|---|---|
| Captura dos campos depois do handshake | Alterar `cmd_data` após o aceite muda a palavra transmitida |
| Conclusão atrasada do contador/FSM | Divisor 1 produz uma subida adicional de SCK |
| `hold_cs` ligado diretamente à seleção | Mudanças externas selecionam o escravo sem comando aceito |
| Seleção e configuração sem captura | Entradas externas podem alterar a sessão em andamento |
| Primeiro deslocamento em CPHA=1 | Possível perda do primeiro bit |
| Comprimentos sem validação/alinhamento definido | Contagem ou dados inconsistentes para palavras curtas/inválidas |
| Parametrização parcial | Larguras inadequadas para certas quantidades de escravos |

O TB original também dirigia estímulos na borda de amostragem, não verificava
todos os modos de forma independente e nem todas as falhas encerravam a simulação
com código de erro.

## Decisões incorporadas

Captura dos campos no handshake, seleção registrada, término na última borda,
tratamento do primeiro bit, retenção de resposta e verificação pelos pinos.
O controlador dedicado ao A121 fixa modo 0, 16 bits e um único SS, acrescentando
ENABLE, espera de partida e sincronização de IRQ.

Os handshakes são síncronos ao clock do módulo. A integração com outro domínio
exige tratamento de CDC.

A reprodução dos defeitos históricos exige recuperar os fontes e testbenches
ausentes. A verificação da implementação atual está descrita no
[README](README.md) e no [plano de verificação](VERIFICATION_PLAN.md).
