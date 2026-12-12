# Ford Diagnostic Pro — Flutter + Android Bluetooth Classic

Aplicativo Android de diagnóstico OBD-II genérico, voltado ao **Ford New Fiesta SE 1.6 Sigma 2013/2014 PowerShift DPS6**. A única escrita permitida é a limpeza de falhas genéricas (modo 04), com confirmação e travas de segurança.

## Funcionalidades implementadas

- Lista adaptadores Bluetooth **já pareados** pelo Android e conecta por RFCOMM SPP ao ELM327 azul.
- Inicialização ELM327, identificação (`ATI`), protocolo (`ATDP`), descoberta de PIDs genéricos suportados.
- Sensores genéricos: temperatura, RPM, velocidade, carga, temperatura de admissão, tensão da ECU, acelerador, avanço de ignição, pressão de admissão e temperatura ambiente quando anunciados.
- Prontidão dos monitores e luz MIL (PID 0101), freeze frame (modo 02) e VIN decodificado com remontagem ISO-TP.
- Leitura de falhas por módulo Ford na rede HS-CAN via UDS somente leitura (PCM, TCM, ABS, direção elétrica e airbag), com endereçamento CAN por módulo.
- Indicador de marcha estimada do PowerShift DPS6 (relação rotação x velocidade, com as relações reais das marchas e do diferencial; não é leitura direta do TCM).
- Leitura de DTCs genéricos modos 03, 07 e 0A, com descrição em português para códigos comuns e pesquisa do código no Google; VIN bruto (0902).
- Limpeza de falhas genéricas (modo 04) somente com veículo parado, velocidade zero e RPM zero confirmados pelo veículo, confirmação do usuário e releitura do modo 03 depois.
- Reconexão automática ao último adaptador após queda de comunicação (até 5 tentativas) e tela mantida acesa enquanto conectado.
- Estatísticas de viagem persistentes (distância e combustível estimado por MAF), com botão para zerar.
- Histórico persistente via `shared_preferences`, limitado a 1.000 entradas, com exportação em PDF e cópia para a área de transferência.
- Não implementa diagnóstico de módulos Ford TCM/ABS/BCM, testes ativos, codificação ou adaptações.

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
- Sem codificação, adaptação ou testes ativos. A limpeza do modo 04 apaga também freeze frame e monitores de prontidão; não corrige defeitos nem limpa falhas específicas do TCM.


## V0.4 — catálogo Ford e roteiro de implementação avançada
O aplicativo agora lista módulos Ford como **catálogo planejado** (não como módulos detectados). Consulte `docs/ARQUITETURA_FORD.md` para os requisitos técnicos de diagnóstico avançado. O acesso TCM/ABS/BCM ainda não foi implementado; esta versão não equivale ao FORScan.
