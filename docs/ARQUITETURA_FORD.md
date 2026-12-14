# Ford Diagnostic Pro — arquitetura

## Veículo-alvo

Ford New Fiesta SE 1.6 Sigma 2013/2014 com transmissão PowerShift DPS6. Adaptador inicial: ELM327 Bluetooth Classic SPP.

## Transporte e conexão

- Android Kotlin gerencia dispositivos Bluetooth já pareados e conexão RFCOMM/SPP.
- A allowlist nativa restringe comandos AT, OBD-II e UDS aos comandos usados pelo aplicativo.
- O serviço UDS de escrita 14FFFFFF é uma exceção deliberada e exclusiva para a limpeza forçada de DTCs, com confirmação e pré-condições verificadas no Flutter.
- O projeto não implementa conexão OBD2 por Wi-Fi.
- A compatibilidade depende do firmware e dos recursos reais do adaptador; clones ELM327 podem não suportar corretamente comandos CAN avançados.

## Funcionalidades já presentes no código

- Flutter: painel de PIDs genéricos, DTCs modos 03/07/0A, prontidão, MIL, freeze frame e leitura de VIN.
- Catálogo de alvos CAN para módulos Ford em HS-CAN e MS-CAN.
- Consultas UDS de leitura 19 02 para DTCs e 22 xxxx para DIDs.
- Configuração de endereçamento físico com AT SH e filtro de resposta AT CRA; restauração com AT AR e AT SH 7DF.
- Confirmação da sessão estendida 10 03 e tentativa de retorno à sessão padrão 10 01.
- Varredura de DIDs com TesterPresent 3E00 em consultas longas e interrupção após uma sequência de ausência de respostas.
- Limpeza UDS 14 FFFFFF no botão de limpeza forçada, restrita aos módulos que respondem positivamente à consulta prévia. A rotina verifica velocidade zero e RPM zero, exige confirmação e confere resposta positiva 54 e leitura posterior.

## Limites de implementação e validação

- Catálogo, endereço candidato e módulo que efetivamente respondeu são estados diferentes; a interface deve mantê-los distintos.
- Os endereços CAN e a disponibilidade de cada módulo precisam ser confirmados no veículo específico.
- O TCM DPS6 ainda não tem conjunto de DIDs proprietários validado para temperatura, marcha real, atuadores ou adaptações.
- O parser exige registros completos de quatro bytes (DTC de três bytes + status de um byte) e rejeita respostas com cauda incompleta. Respostas negativas UDS (7F 19 + NRC) são diferenciadas de respostas positivas sem DTCs. A validação de formato no veículo ainda depende de captura bruta.
- O uso de 14 FFFFFF não corrige defeitos ativos e pode apagar informações úteis ao diagnóstico.
- Não há validação física recente com o ELM327 conectado ao veículo.

## Fora do escopo até validação

- Reset KAM do TCM, adaptação de embreagem, programação e codificação.
- Testes ativos de atuadores, freios, airbag ou direção.
- Comandos de escrita UDS diferentes da limpeza explícita 14 FFFFFF.
- Conexão OBD2 por Wi-Fi.

## Evolução segura

1. Concluir testes automatizados de parser, estados UDS, timeouts e restauração de sessão/endereço.
2. Compilar o código Android nativo sem empacotar APK.
3. Validar comunicação somente leitura no veículo, começando por PCM e depois TCM.
4. Registrar respostas brutas, condições do teste e identificadores de módulos antes de habilitar qualquer parâmetro específico.
