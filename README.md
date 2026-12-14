# Ford Diagnostic Pro

Aplicativo Android em Flutter para diagnóstico OBD-II e diagnóstico Ford, com foco inicial no **Ford New Fiesta SE 1.6 Sigma 2013/2014 com transmissão PowerShift DPS6**.

## Conexão

- Conexão com adaptadores ELM327 Bluetooth Classic já pareados no Android, usando RFCOMM/SPP.
- Não há conexão OBD2 por Wi-Fi no escopo do projeto.
- A compatibilidade depende da qualidade e dos recursos reais do adaptador ELM327 utilizado.

## Funcionalidades presentes no código

- Inicialização e identificação do ELM327, protocolo e PIDs genéricos suportados.
- Painel de sensores OBD-II: temperatura do motor, RPM, velocidade, carga, temperatura de admissão, tensão, acelerador, avanço, pressão de admissão e temperatura ambiente, quando disponíveis.
- Leitura de DTCs genéricos nos modos 03, 07 e 0A; prontidão dos monitores, MIL, freeze frame e VIN.
- Consultas UDS de leitura (serviços 19 e 22) com endereçamento físico CAN para os módulos catalogados nas redes HS-CAN e MS-CAN.
- Explorador e varredura de DIDs somente leitura.
- Indicador de marcha DPS6 estimada por relação entre RPM e velocidade; não é leitura direta do TCM.
- Estatísticas de viagem e consumo estimado pelo MAF, gráficos locais e histórico com exportação PDF/CSV/cópia.

## Limpeza de falhas

O aplicativo mantém dois fluxos distintos:

- **Limpeza OBD-II modo 04:** com confirmação do usuário e verificações de velocidade e RPM.
- **Limpeza UDS forçada (14 FFFFFF):** botão preservado para tentar a limpeza completa dos DTCs nos módulos que responderem positivamente à consulta UDS na rede selecionada. Exige confirmação, velocidade zero e RPM zero confirmados, consulta prévia, resposta positiva de limpeza e verificação posterior.

A limpeza apaga informações úteis ao diagnóstico e não corrige defeitos físicos. Falhas causadas por defeitos ativos podem retornar. Não execute a rotina sem compreender o risco e sem veículo imobilizado.

## O que ainda não está validado

- A presença de um módulo no catálogo não significa que ele esteja instalado, acessível ou que tenha respondido no veículo.
- Os endereços CAN e a comunicação UDS precisam ser confirmados no New Fiesta específico e com o adaptador utilizado.
- Respostas UDS negativas são identificadas separadamente de uma leitura positiva sem DTCs; o acesso ao TCM DPS6, a leitura de DIDs proprietários e os resultados no veículo ainda precisam de validação com capturas reais.
- O parser UDS agora rejeita registros incompletos: cada DTC precisa conter três bytes de código e um byte de status. A interpretação só será considerada validada no veículo após captura bruta.
- Não há validação física recente com o adaptador conectado ao carro.
- Não estão habilitados procedimentos de adaptação de embreagem, reset KAM, programação ou testes ativos de atuadores.

## Desenvolvimento e validação

A validação automatizada executa:

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
```

O workflow de correções roda análise e testes sem gerar APK. Uma compilação Android só deve ser solicitada depois das correções e validações previstas.

## Preparar e executar localmente

Pré-requisitos: Flutter SDK, Android SDK e aparelho Android com Bluetooth habilitado.

```bash
flutter doctor
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter run
```

Antes de conectar, pareie o ELM327 nas configurações Bluetooth do Android. O app usa Bluetooth Classic RFCOMM/SPP; adaptadores BLE puros não são suportados pelo transporte atual. A chave HS/MS do adaptador, quando existir, precisa estar na rede correspondente à consulta.

Faça as primeiras leituras com o veículo imobilizado e a ignição na condição recomendada pelo fabricante. Não execute limpeza de DTCs sem entender o efeito de apagar dados de diagnóstico.

## Documentação

- `docs/AUDITORIA_TECNICA_2026-12-14.md`: achados, correções e pendências da auditoria.
- `docs/ARQUITETURA_FORD.md`: arquitetura e limites técnicos.
- `docs/ROADMAP.md`: etapas futuras.
- `docs/TESTE_NO_CARRO.md`: roteiro de validação física.

## Princípios do projeto

- Preservar telas e funcionalidades existentes.
- Não confundir catálogo, tentativa de consulta e módulo que realmente respondeu.
- Não inventar DIDs, parâmetros ou procedimentos Ford.
- Diferenciar valores medidos de estimativas.
- Manter o botão de limpeza forçada, com controles de segurança e transparência.
- Não gerar APK enquanto as correções desta etapa não forem concluídas.
