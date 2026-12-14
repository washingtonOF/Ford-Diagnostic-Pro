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

## Parâmetros Ford IDS documentados para DPS6

O boletim Ford TSB 13-9-4, aplicável a Fiesta 2011–2014 e Focus 2012–2014 com DPS6, prescreve parâmetros IDS Datalogger para investigar trepidação de embreagem. A lista inclui:

| PID IDS | Significado funcional | Observação |
|---|---|---|
| `CLUTCH_A_OPEN` | Embreagem A completamente aberta — valor medido | Estado/posição reportada pelo IDS |
| `CLUTCH_B_OPEN` | Embreagem B completamente aberta — valor medido | Estado/posição reportada pelo IDS |
| `ISS_A_RAW` | Velocidade bruta do eixo de entrada A | Relacionado à embreagem A e marchas 1, 3 e 5 |
| `ISS_B_RAW` | Velocidade bruta do eixo de entrada B | Relacionado à embreagem B e marchas 2, 4, 6 e ré |
| `RPM TCM` | Rotação reportada pelo TCM | Nome exibido no IDS |
| `GEAR_CMD` | Marcha comandada | Não equivale necessariamente à marcha efetivamente engatada |
| `APP1` | Sinal do pedal do acelerador | O procedimento monitora APP1 durante aceleração |

Fontes:
- Ford TSB 13-9-4 (DPS6 shudder): https://www.fordservicecontent.com/pubs/content/~WT/~MUS~LEN/3610/tsb13-09-04.pdf
- Ford TSB 13-4-5 (lista de PIDs e explicação de ISS_A/ISS_B): https://www.fordservicecontent.com/pubs/content/~WT/~MUS~LEN/3581/tsb13-04-05.pdf
- OBD-II System Operation Summary for Fiesta, página 105: https://www.fordservicecontent.com/ford_content/catalog/motorcraft/OBDSM1301_16.pdf

### Limite de uso do procedimento

O TSB descreve uma rotina profissional de diagnóstico com IDS/VCM e recomenda conexão USB com fio para qualidade da gravação. A rotina envolve condução e análise de dados durante um evento de trepidação. O Ford Diagnostic Pro não deve reproduzir ou recomendar esse teste como procedimento automático ou seguro para execução pelo motorista.

O boletim anterior TSB 13-4-5 descreve análise da variação de RPM do ISS_A_RAW durante o evento e um critério de avaliação de 250 RPM no contexto específico do procedimento Ford. Esse valor não deve ser transformado em alerta universal do aplicativo: depende do procedimento, ferramenta, calibração e condições descritas pelo fabricante.

## Parâmetros e DIDs: não confundir

Os nomes acima são PIDs/dados de diagnóstico da ferramenta Ford IDS. A documentação consultada não estabelece equivalência direta com identificadores UDS DID de quatro dígitos.

Portanto:
- Não converter nomes IDS em DIDs por suposição.
- Não preencher o catálogo de DIDs com identificadores inventados.
- Não exibir valor numérico, unidade ou escala sem documentação correspondente.
- Não afirmar que um PID IDS é acessível via ELM327 genérico.

## Critério de implementação no Ford Diagnostic Pro

1. Manter DTCs UDS do TCM separados dos parâmetros de dados ao vivo.
2. Modelar os PIDs IDS como catálogo de referência, não como parâmetros já implementados.
3. Só adicionar um parâmetro ao painel depois de documentar o identificador exato usado pelo protocolo acessível, fórmula/unidade, condições de leitura e resposta real da ECU.
4. Marcar como candidato qualquer endereço CAN, serviço ou DID ainda não confirmado no veículo específico.
5. Não habilitar rotinas de adaptação, aprendizagem, programação ou testes ativos com base apenas em documentação de PIDs.
6. Distinguir marcha comandada (`GEAR_CMD`) de marcha efetivamente engatada (`GEAR_ENGAGED`) quando ambas estiverem disponíveis e comprovadas.

## Limites da transmissão e do diagnóstico

A DPS6 usa embreagem seca e não possui sensor dedicado de temperatura da transmissão, conforme a documentação OBD-II Ford.
O TCM monitora sensores de velocidade dos dois eixos de entrada (I1SS/I2SS) e do eixo de saída (OSS). O documento Ford lista falhas associadas a esses circuitos, como P0715/P0716/P0717 para I1SS, P2765/P2766/P2767 para I2SS e P0720/P0721/P0722 para OSS.

A documentação é referência técnica para a arquitetura DPS6, não prova de que o ELM327 do usuário consiga acessar os mesmos dados do IDS. A confirmação de comunicação, endereços e valores depende de captura bruta no veículo com adaptador compatível.

## DTCs DPS6 revisados com referência de fábrica

A tabela de DTC do manual de serviço Ford para a DPS6/6DCT250 identifica os códigos de marcha presa individualmente:
- `P072B`: ré; `P072C`: 1ª; `P072D`: 2ª; `P072E`: 3ª; `P072F`: 4ª; `P073A`: 5ª; `P073B`: 6ª. A mesma documentação relaciona os tambores de mudança 1 e 2 às respectivas marchas ímpares/pares e ré.
- `P2801`/`P2802`/`P2803` descrevem faixa/desempenho, circuito baixo e circuito alto do sensor de faixa B; `P2805` indica correlação entre os sinais A/B. O resumo OBD Ford descreve também o sensor A nos códigos `P0706`–`P0708`.
- `P07A2`/`P07A3` identificam embreagem A presa desligada/engatada; `P07A4`/`P07A5` fazem o mesmo para a embreagem B.

O resumo OBD Ford descreve a arquitetura de saída da DPS6: `P0805`, `P087A`, `P2831` e `P2836` são falhas ATIC; `P0806`/`P087B` são falhas dos sensores Hall; `P0809`/`P087E` e `P2835`/`P283A` são falhas de sequência. Isso é uma descrição do sistema Ford, não um diagnóstico de componente físico isolado.

Fontes consultadas:
- Ford 2012 MY OBD System Operation Summary for Fiesta, seção DPS6, especialmente páginas 105–106: https://www.fordservicecontent.com/ford_content/catalog/motorcraft/OBDSM1201_16.pdf
- Manual de serviço Ford 2014 EcoSport, DPS6/6DCT250, tabela de DTC do TCM e condições de falha: https://stockespecas.com.br/wp-content/uploads/2023/09/codigo-de-falhas.pdf

As descrições do catálogo são resumos em português. Elas não substituem os testes pinpoint Ford nem autorizam inferir qual componente deve ser substituído.

## Revisão complementar do catálogo DTC

Consulta adicional do Ford 2019 MY OBD System Operation Summary (seção DPS6, páginas 315–318) e do manual de serviço Fiesta 2014/2016 confirmou os seguintes pontos:

- `P06A6`, `P06A7` e `P06A8` correspondem a falhas de alimentação/referência dos sensores I1SS, I2SS e OSS, respectivamente.
- `U0100` é armazenado quando o TCM deixa de receber mensagens CAN do ECM; não significa perda de comunicação entre TCM e PCM.
- `P2872` é embreagem A presa engatada. `P287A` é embreagem B presa engatada.
- O manual DPS6 também lista `P286F` (tempo de desengate da embreagem A lento), `P2877` (tempo de desengate da embreagem B lento) e `P287B` (calibração do garfo não aprendida).
- `P090B` é falha de desempenho do circuito do atuador da embreagem B; `P285C` e `P2860` são falhas de desempenho dos circuitos dos atuadores dos tambores A e B.
- `P0741` é uma falha de embreagem do conversor de torque, arquitetura que não existe na DPS6 de dupla embreagem seca. A entrada foi retirada do catálogo específico.
- `P2871`, `P0807`, `P0808`, `P0810`, `P0901` e `P2787` foram removidos do catálogo específico enquanto não houver confirmação de aplicabilidade/definição no manual DPS6 consultado. O código desconhecido continuará exibindo a mensagem de descrição não cadastrada, em vez de uma descrição genérica possivelmente enganosa.

Fontes:
- Ford 2019 MY OBD System Operation Summary for Gasoline Engines, DPS6, pp. 315–318: https://www.fordservicecontent.com/Ford_Content/catalog/motorcraft/OBDSM1900.pdf
- Ford Fiesta 2014 Workshop Manual, DPS6 DTC chart and pinpoint tests: https://vnx.su/content/avto/ford/fiesta-2014/Resources/Service_Manual/serg1635863.htm
- Ford Fiesta 2016 DPS6 Pinpoint Test N: https://lemon-manuals.la/Ford/2016/Fiesta%20S%2C%204D%20Hatchback%2C%20Automatic%20DCT%20Trans/Repair%20and%20Diagnosis/Transmission/Automatic%20Trans/Automatic%20Transmission%20-%206-Speed%20POWERSHIFT%20Transmission%20-%20DPS6%2F6DCT250/Diagnosis%20And%20Testing/Automatic%20Transmission/Pinpoint%20Test%28s%29/Pinpoint%20Test%20N%20%3A%20Check%20Clutch%20PIDS/Notes/

As descrições são resumos de referência e não identificam sozinhas a peça defeituosa. O diagnóstico deve seguir o teste pinpoint aplicável ao ano/modelo e à calibração do veículo.
