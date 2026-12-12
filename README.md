# Ford Diagnostic Pro — Flutter + Android Bluetooth Classic

Aplicativo Android de diagnóstico **somente leitura**, voltado ao **Ford New Fiesta SE 1.6 Sigma 2013/2014 PowerShift DPS6**.

## Funcionalidades implementadas

- Lista adaptadores Bluetooth **já pareados** pelo Android e conecta por RFCOMM SPP ao ELM327 azul.
- Inicialização ELM327, identificação (`ATI`), protocolo (`ATDP`), descoberta de PIDs genéricos suportados.
- Sensores genéricos: temperatura, RPM, velocidade, carga, temperatura de admissão e tensão da ECU quando anunciados.
- Leitura de DTCs genéricos modo 03; consulta bruta de pendentes (07), permanentes (0A) e VIN (0902).
- Histórico persistente via `shared_preferences`, limitado a 1.000 entradas.
- Não implementa diagnóstico de módulos Ford TCM/ABS/BCM nem testes ativos. Não apaga falhas.

## Preparar no VS Code (Windows)

**Pré-requisitos:** Flutter SDK no PATH, Android SDK, celular Android com depuração USB, cabo USB. Não precisa abrir emulador.

Abra um terminal PowerShell em uma pasta de trabalho, por exemplo `C:\Projetos`:

```powershell
flutter doctor
flutter create --org com.example ford_diagnostic_pro
```

**Depois** copie o conteúdo deste pacote para dentro da pasta `ford_diagnostic_pro`, substituindo os arquivos correspondentes (`lib`, `android/app/src/main`, `pubspec.yaml`, README e `.gitignore`). Não exclua os arquivos gerados por `flutter create`.

```powershell
cd ford_diagnostic_pro
flutter pub get
flutter devices
flutter run
```

O Android deve estar com o ELM327 pareado nas configurações do sistema antes de usar o botão **Pareados**. Teste com o carro parado, ignição ligada e o motor desligado no primeiro contato.

## Gerar APK

```powershell
flutter build apk --debug
```

Arquivo esperado no computador: `build\app\outputs\flutter-apk\app-debug.apk`. O APK de release requer configuração de assinatura para distribuição; `flutter build apk --release` pode ser usado para testes locais conforme configuração do Flutter.

## Subir ao GitHub

```powershell
git init
git add .
git commit -m "feat: primeiro diagnostico OBD2 Ford com ELM327"
git branch -M main
git remote add origin https://github.com/SEU_USUARIO/ford-diagnostic-pro.git
git push -u origin main
```

Crie o repositório vazio no GitHub antes de executar `git push`; substitua `SEU_USUARIO`. Não envie arquivos de assinatura, segredos nem histórico do veículo.

## Limitações importantes

- Este pacote é **código-fonte**, não APK pronto. Precisa do scaffold `flutter create` e compilação no seu computador.
- Ainda não houve teste físico com seu adaptador. Clones ELM327 variam em estabilidade e protocolos.
- Os módulos Ford proprietários podem exigir HS-CAN/MS-CAN e hardware compatível. Não garantimos acesso ao TCM com o ELM327 azul.
- O leitor DTC básico é preliminar e precisa ser validado com respostas reais antes de ser usado como diagnóstico conclusivo.
- Sem comandos de apagamento, codificação, adaptação ou atuação.


## V0.4 — catálogo Ford e roteiro de implementação avançada
O aplicativo agora lista módulos Ford como **catálogo planejado** (não como módulos detectados). Consulte `docs/ARQUITETURA_FORD.md` para os requisitos técnicos de diagnóstico avançado. O acesso TCM/ABS/BCM ainda não foi implementado; esta versão não equivale ao FORScan.


## V0.9 — perfis esportivos e monitor da transmissão
- Painel de condução com perfis ECO, SPORT, NORMAL, ROAD, POWER e DIAGNOSTIC; a seleção é salva localmente.
- Indicadores de cada perfil usam apenas PIDs genéricos efetivamente lidos e estimativas já disponíveis no app.
- Interface visual PRND e indicador 1ª–6ª adicionados. A marcha numérica pode ser lida pelo PID SAE 01A4 quando a ECU anuncia suporte; a posição P/R/N/D continua dependendo da comunicação proprietária TCM/DPS6. O código 1 do PID pode ser ambíguo entre 1ª e ré.
- Os perfis não alteram ECU, acelerador ou estratégia de troca de marchas. São modos de visualização/telemetria.
- A DPS6 não possui sensor de temperatura da transmissão conforme documentação Ford; esse valor não será inventado nem exibido como leitura real.
- Ver `docs/V09_STATUS.md` para limites e próximos passos.
