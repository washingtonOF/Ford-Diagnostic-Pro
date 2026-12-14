# Referências técnicas — PowerShift DPS6

## Veículo-alvo

Ford New Fiesta 1.6 Sigma, ano-modelo 2013/2014, transmissão PowerShift DPS6.

## Achado confirmado: temperatura da transmissão

O documento Ford **2013 MY OBD-II System Operation Summary for Fiesta**, na seção de transmissão DPS6 (página 105 do PDF), informa que a DPS6 utiliza embreagem seca e que não possui sensor de temperatura da transmissão.

Consequência para o Ford Diagnostic Pro:
- Não implementar nem anunciar um PID/DID de temperatura interna da transmissão como se houvesse um sensor dedicado.
- Não estimar temperatura da transmissão a partir de temperatura do motor ou de outros sensores.
- Se futuramente houver um valor calculado/estimado, ele deverá ser identificado explicitamente como estimativa e só poderá existir com método documentado.

Fonte Ford:
- https://www.fordservicecontent.com/ford_content/catalog/motorcraft/OBDSM1301_16.pdf

## Parâmetros de diagnóstico usados pela ferramenta Ford

A documentação de diagnóstico DPS6 descreve um conjunto de dados selecionados no IDS Datalogger para investigação de trepidação:
- `ISS_A_RAW`
- `RPM TCM`
- `CLUTCH_A_OPEN`
- `CLUTCH_B_OPEN`
- `GEAR_CMD`
- `APP1`

Esses identificadores são nomes de PIDs/dados exibidos no IDS. A documentação consultada não estabelece equivalência direta com identificadores UDS DID de quatro dígitos. Portanto, não converter esses nomes em DIDs por suposição.

Fonte técnica de procedimento:
- https://lemon-manuals.org.ua/Ford/2019/Fiesta%20ST/Repair%20and%20Diagnosis%20%28Single%20Page%29/Transmission/Automatic%20Trans/DPS6-7B546%20Guided%20Routine/Pinpoint%20Tests/Pinpoint%20Tests%20A%3A%20DPS6%20Clutch%20Concern%20Pinpoint%20Test/

## Critério de implementação

1. Manter DTCs UDS do TCM separados dos parâmetros de dados ao vivo.
2. Não apresentar os nomes de PID do IDS como DIDs UDS.
3. Só adicionar um parâmetro ao painel depois de documentar o identificador exato, fórmula/unidade, condições de leitura e resposta real da ECU.
4. Marcar como candidato qualquer endereço CAN, serviço ou DID ainda não confirmado no veículo específico.
5. Não habilitar rotinas de adaptação, aprendizagem, programação ou testes ativos com base apenas em documentação de PIDs.

## Limitações

A documentação é referência técnica para a arquitetura DPS6, não prova de que o ELM327 do usuário consiga acessar os mesmos dados do IDS. A confirmação de comunicação, endereços e valores depende de captura bruta no veículo com adaptador compatível.
