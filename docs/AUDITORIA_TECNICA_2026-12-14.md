# Auditoria tecnica inicial — 14/12/2026

## Base analisada
- APK recebido: `app-debug.apk`, 161.152.581 bytes.
- Conteudo descompactado: 224.455.376 bytes em 549 entradas.
- Estrutura Flutter Android com bibliotecas para `arm64-v8a`, `armeabi-v7a` e `x86_64`.
- O APK inclui `kernel_blob.bin` (71.150.320 bytes), tres copias de `libflutter.so` (uma por ABI) e `libVkLayer_khronos_validation.so` (15.684.360 bytes).
- A origem de build indica compilacao Flutter debug; nao e uma build final de distribuicao.
- O codigo-fonte em `main` informa versao `0.8.0+8`. O numero de versao interno do APK ainda precisa ser extraido com ferramenta AAPT/Android SDK; nao presumir que corresponde ao pubspec.

## Referencia do repositorio
- Branch principal analisada: `main`.
- Commit analisado: `521055b910e4f20b9cda09502ca316850095f50c`.
- Workflow 66: concluido com sucesso em 13/12/2026; executou analise, testes e build APK debug.
- Backup preservado em `backup/pre-audit-2026-12-14`.
- Trabalho isolado em `fix/audit-safety-uds-2026-12-14`; nenhuma alteracao foi feita diretamente em `main`.

## Achados prioritarios

### 1. Limpeza UDS tinha escopo mais amplo que a descricao
A rotina `clearModuleDtcs()` percorria `activeModules`. Na rede HS isso inclui PCM, TCM, ABS, PSCM e RCM; na MS inclui BCM, IPC, HVAC, PAM e APIM. A descricao da confirmacao citava PCM/TCM, mas o loop podia enviar `14FFFFFF` a todos os modulos da rede ativa. O comando tambem estava liberado na lista nativa de comandos.

**Correcao aplicada nesta branch:** limpeza UDS reativada de forma controlada — confirmacao explicita da rede, trava de velocidade zero e motor desligado, envio apenas a modulos que responderem positivamente ao 19 02, aceitacao apenas com resposta 54 e verificacao posterior. Validacao fisica controlada ainda pendente.

### 2. Sessao UDS estendida sem confirmacao e sem retorno explicito
As rotinas enviavam `1003` e prosseguiam sem confirmar resposta positiva `50 03`; tambem nao solicitavam retorno a sessao padrao.

**Correcao aplicada nesta branch:** helper valida resposta positiva da sessao estendida e helper de retorno `1001` valida `50 01`. As rotinas de leitura UDS tentam restaurar a sessao padrao no encerramento. O Android permite agora `1001`. As consultas por modulo foram isoladas: falha de sessao em um modulo e registrada e nao impede a tentativa nos modulos seguintes.

### 3. Varredura fina de 256 DIDs
A varredura podia continuar mesmo apos sequencias longas de ausencia de resposta, e nao mantinha explicitamente a sessao UDS ativa.

**Correcao aplicada nesta branch:** envio de TesterPresent `3E00` a cada 20 consultas e interrupcao apos 12 respostas consecutivas de ausencia de dados. O Android permite `3E00`.


### 4. Restauracao do filtro de recepcao ELM327
As rotinas de consulta por modulo executam `AT CRA` para filtrar a resposta do modulo selecionado e depois chamam `AT AR` para voltar a recepcao adaptativa. O comando `AT AR` nao estava na allowlist nativa, portanto a restauracao era recusada silenciosamente.

**Correção aplicada nesta branch:** `AT AR` foi liberado como comando exato. A allowlist nativa foi posteriormente restringida aos comandos AT realmente usados pelo app. O único serviço UDS de escrita permitido é `14FFFFFF`, necessário ao botão de limpeza forçada e protegido pelo fluxo explícito de confirmação, verificação de velocidade/RPM, consulta prévia `19 02`, aceitação apenas de resposta `54` e verificação posterior. Nenhum outro serviço UDS de escrita foi liberado.

### 5. Respostas ISO-TP indexadas incompletas
O parser aceitava sequencias indexadas com lacunas ou comprimento anunciado maior que os bytes recebidos, devolvendo fragmentos como se fossem uma resposta completa.

**Correcao aplicada nesta branch:** exige indices contiguos iniciando em zero e comprimento total valido; respostas truncadas ou com lacunas agora retornam lista vazia. Foram acrescentados testes para os dois casos e para uma resposta indexada completa. A tela de VIN tambem deixou de exibir a resposta ELM bruta como se fosse o VIN quando a decodificacao falha.


### 6. Interpretação do status byte dos DTCs UDS
O status byte UDS possui bits distintos para falha detectada no último teste (bit 0), falha detectada no ciclo de operação atual (bit 1) e DTC confirmado (bit 3). Tratar o bit 0 isoladamente como "ativa agora" era impreciso.

**Correção aplicada nesta branch:** a tela distingue falha detectada no último teste, falha neste ciclo e confirmação. O parser aceita somente registros completos com DTC de três bytes e status de um byte; se houver cauda incompleta, rejeita a resposta inteira para não publicar DTC parcial. A detecção de resposta procura a assinatura positiva `59 02` ou a negativa referente ao serviço `19` (`7F 19 NRC`), inclusive quando há bytes de prefixo antes da assinatura. A interface agora diferencia resposta negativa (NRC) de uma leitura positiva sem DTCs, evitando exibir uma recusa como “nenhuma falha armazenada”. Foram acrescentados testes para registros completos, múltiplos registros, DTC zero, prefixos, NRCs e respostas truncadas. A validação com captura bruta no veículo continua pendente.

## Tamanho do APK
O tamanho elevado e explicado em parte pelo pacote debug e pela inclusao simultanea de tres arquiteturas. O arquivo `kernel_blob.bin` e as bibliotecas nativas representam a maior parte do tamanho descompactado. A proxima avaliacao deve comparar build release e APKs separados por ABI, sem gerar distribuicao ate os testes passarem.

## Limitacoes ainda abertas
- Nao foi possivel executar o APK no Android nem conectar a um ELM327 nesta auditoria.
- Enderecos CAN de PCM/TCM/ABS/PSCM/RCM e MS-CAN ainda exigem validacao no Fiesta especifico.
- Nao ha prova fisica de que o TCM DPS6 responda a UDS 19/22 ou aos DIDs candidatos.
- O parser de DTC UDS e a interpretacao de respostas negativas precisam de mais casos de teste.
- O numero interno de versao do APK precisa ser confirmado com Android SDK/AAPT.
- A versao APK debug nao deve ser tratada como build de distribuicao.

## Proxima validacao
1. Executar `flutter analyze` e `flutter test` nesta branch.
2. Revisar parser UDS e estados de resposta (positivo, negativo, sem resposta).
3. Validar comunicacao somente leitura no veiculo, primeiro PCM e depois TCM.
4. Somente apos isso avaliar uma build release e reducao por ABI.
