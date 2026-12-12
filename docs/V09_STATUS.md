# Ford Diagnostic Pro V0.9 — status de desenvolvimento

## Branch
`feature/v0.9-sport-dashboard-gears`

## Implementado nesta branch
- Perfis selecionáveis ECO, SPORT, NORMAL, ROAD, POWER e DIAGNOSTIC.
- Perfil selecionado salvo localmente com SharedPreferences.
- Painel esportivo com leituras OBD-II genéricas existentes: velocidade, RPM, carga calculada e temperatura do motor.
- ECO/ROAD exibem estimativas de consumo/distância quando os dados necessários estão disponíveis; os avisos identificam essas informações como estimativas.
- Painel de transmissão DPS6 com indicação visual de P/R/N/D e marchas 1ª–6ª, sem afirmar posições não confirmadas pela ECU/TCM.
- Leitura opcional do PID SAE 01A4 quando a ECU anuncia suporte; o código 1 é tratado como ambíguo entre ré e primeira marcha.
- Documentação dos limites atuais de acesso ao TCM DPS6 e dos componentes que ainda não têm leitura implementada.
- Versão do app: 0.9.0+9.

## Não implementado ou não validado
- Posição P/R/D real: depende de comunicação e parâmetros compatíveis com o TCM DPS6; não é inferida pelo painel.
- PIDs Ford proprietários do TCM, TRS, I1SS, I2SS, OSS e atuadores: não implementados/validados.
- Os perfis são modos de visualização/telemetria; não alteram mapas, potência, resposta do acelerador ou estratégia do câmbio.
- A DPS6 utiliza embreagens secas; não há leitura de temperatura de fluido da transmissão a apresentar como dado real.
- Não há suporte a testes ativos, adaptações, aprendizagem, programação ou apagamento de falhas do TCM.
- O adaptador ELM327 Bluetooth ainda precisa ser testado fisicamente no veículo. O acesso a módulos Ford pode exigir interface e protocolo compatíveis com a rede CAN e ISO-TP.

## Validação de código
O workflow `.github/workflows/ford-v08-apk.yml` executa somente:
1. `flutter pub get`
2. `flutter analyze --no-fatal-infos`
3. `flutter test`

A execução associada ao commit `431cc90e92cdbdf36e67d6d863da4fe7e560a62d` concluiu com sucesso.

## Regra de empacotamento
A compilação e a publicação do APK foram retiradas do workflow automático. Não gerar APK durante esta etapa de correções. A compilação só deverá ser retomada mediante autorização explícita do usuário.

## Critério para considerar o diagnóstico funcional
Uma leitura só poderá ser considerada funcional após verificar a resposta real da ECU/TCM e validar os dados com o veículo e uma interface compatível. Testes automatizados com respostas simuladas validam o parser, não comprovam comunicação física com o carro.
