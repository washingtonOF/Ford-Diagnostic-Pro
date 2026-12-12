# Ford Diagnostic Pro V0.9 — status de desenvolvimento

## Implementado nesta branch
- Perfis selecionáveis ECO, SPORT, NORMAL, ROAD, POWER e DIAGNOSTIC.
- Perfil selecionado salvo localmente com SharedPreferences.
- Painel esportivo com leituras OBD-II genéricas já existentes: velocidade, RPM, carga calculada e temperatura do motor.
- ECO/ROAD exibem estimativas de consumo/distância quando os dados necessários estão disponíveis; avisos deixam claro que são aproximações.
- Interface visual de transmissão com PRND e 1ª–6ª.
- Leitura opcional do PID SAE 01A4 quando a ECU anuncia suporte: status numérico de marcha e relação; o código 1 permanece ambíguo entre 1ª e ré.
- Versão do app atualizada para 0.9.0+9.

## Ainda não implementado / não validado
- A posição P/R/N/D continua indisponível sem comunicação proprietária com o TCM DPS6. A marcha numérica pode ser exibida somente se a ECU anunciar e responder ao PID SAE 01A4; caso contrário, o painel informa que não há suporte.
- Não foi adicionado nenhum PID Ford inventado ou inferido. O monitor permanece explicitamente indisponível quando não há fonte validada.
- Os perfis são modos de visualização/telemetria; não mudam mapas, potência, resposta do acelerador nem estratégia de câmbio.
- Não há temperatura de transmissão para a DPS6: a documentação Ford informa que a transmissão seca não possui sensor de temperatura.
- Não há suporte a testes ativos, adaptações, aprendizagem, programação ou apagamento de falhas do TCM.
- O adaptador ELM327 Bluetooth azul ainda precisa ser testado fisicamente; acesso a módulos Ford pode exigir hardware/protocolo compatível com HS-CAN e suporte a CAN/ISO-TP.

## Validação
- O workflow de CI foi atualizado para executar análise estática, testes e build APK debug também nesta branch.
- A compilação e os testes ainda precisam concluir no GitHub Actions.
- Mesmo com build verde, a leitura de marcha só poderá ser considerada funcional após validação com o veículo e ferramenta de diagnóstico compatível.
