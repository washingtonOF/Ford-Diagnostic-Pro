# Roadmap

1. **Conectividade (implementada, a validar):** Bluetooth Classic SPP, comandos AT, erros e timeouts.
2. **OBD2 genérico (parcial):** PIDs, DTCs, VIN, freeze-frame, monitores e protocolos. Melhorar parser de respostas multi-frame.
3. **Histórico (parcial):** banco SQLite com sessões, gráficos e exportação CSV/PDF.
4. **Ford (planejado):** identificar redes HS-CAN/MS-CAN e módulos PCM, TCM DPS6, ABS, BCM, PSCM e IPC; usar apenas comandos documentados/validados.
5. **Testes seguros (planejado):** monitoramento passivo primeiro; testes ativos somente com protocolo confirmado, veículo parado e controles específicos.
6. **Qualidade:** testes unitários, testes em aparelho Android e revisão de falhas reais.

7. **V0.9 — painel de condução:** perfis ECO/SPORT/NORMAL/ROAD/POWER/DIAGNOSTIC e interface PRND/1ª–6ª; seleção persistida. A leitura real da marcha permanece pendente de TCM.
8. **DPS6 — próximo passo técnico:** implementar identificação de ECU, cabeçalhos CAN e ISO-TP de forma isolada e somente leitura; validar respostas e PIDs Ford em veículo real antes de habilitar PRND/GEAR_CMD. Não presumir que ELM327 azul oferece acesso completo.
