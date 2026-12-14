# Roadmap — Ford Diagnostic Pro

## Diretriz

Construir um **Especialista Ford**, começando pelo New Fiesta 1.6 Sigma PowerShift DPS6. A conexão OBD2 será por Bluetooth (ELM327); Wi-Fi OBD2 está fora do escopo.

## Fase 0 — Estabilidade e segurança (em andamento)

- [x] Preservar o botão de limpeza UDS forçada com confirmação e verificações de segurança.
- [x] Confirmar sessão UDS estendida e tentar restaurar a sessão padrão.
- [x] Manter TesterPresent em varreduras longas de DIDs.
- [x] Restringir comandos AT nativos a uma allowlist explícita.
- [x] Rejeitar respostas ISO-TP indexadas incompletas.
- [x] Remover a exceção não comprovada de registro DTC UDS de três bytes e rejeitar caudas incompletas.
- [ ] Ampliar testes de estados UDS: positivo, negativo, timeout e restauração de sessão/endereço. Testes de parser positivo/truncado já foram adicionados.
- [ ] Validar a compilação nativa Android sem gerar APK.
- [ ] Fazer validação física com ELM327 no veículo, quando disponível.

## Fase 1 — Diagnóstico Ford avançado

- Consolidar identificação de rede HS-CAN/MS-CAN e módulos efetivamente responsivos.
- Validar endereços CAN e consultas UDS no New Fiesta específico.
- Priorizar o TCM DPS6: DTCs, status, dados identificados por DIDs comprovados e temperatura somente quando confirmada.
- Registrar capturas brutas e condições de teste para cada parâmetro validado.

## Fase 2 — Painel e telemetria

- Melhorar gráficos e atualização de sensores em tempo real.
- Alertas configuráveis com limites documentados.
- Melhorar gravação de sessões e comportamento em segundo plano, respeitando limites do Android.

## Fase 3 — Histórico e manutenção

- Histórico estruturado de diagnósticos e viagens.
- Relatórios PDF/CSV com distinção entre dados medidos e estimados.
- Lembretes de manutenção configuráveis.

## Fase 4 — Desempenho

- Medições de aceleração e desempenho apenas com método e limitações explicitados.
- Potência e torque estimados claramente identificados como estimativas.

## Fase 5 — Expansão

- BLE somente se houver suporte real e comprovado no adaptador.
- Android Auto e expansão para outros modelos Ford após estabilizar o veículo-alvo.

## Regras permanentes

- Não remover telas ou botões existentes sem autorização.
- Não inventar DIDs, parâmetros ou endereços.
- Não habilitar programação, adaptações ou testes ativos sem documentação e validação.
- Não tratar módulo catalogado como módulo detectado.
- Não gerar APK antes de concluir as correções e obter autorização.
