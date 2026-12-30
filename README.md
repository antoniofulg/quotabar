# QuotaBar

App nativo e leve para **macOS (Swift 6 + SwiftUI + AppKit)** para acompanhar em tempo real os limites, o ritmo de consumo, o banco de reset semanal e a atividade dos últimos 7 dias das suas assinaturas de IA (**Claude**, **Codex / OpenAI** e **Antigravity**) direto na **barra de menu** ou em um **painel flutuante compacto**.

<p align="center">
  <img src="docs/screenshots/menubar-dark.png" height="36" alt="QuotaBar na barra de menu do macOS" />
</p>

<p align="center">
  <img src="docs/screenshots/limits-dark.png" width="260" alt="QuotaBar — Limites (Modo Escuro)" />
  &nbsp;
  <img src="docs/screenshots/limits-light.png" width="260" alt="QuotaBar — Limites (Modo Claro)" />
  &nbsp;
  <img src="docs/screenshots/weekly-dark.png" width="260" alt="QuotaBar — Atividade 7 dias" />
</p>

## Recursos
- **Barra de menu com logos oficiais (zero cliques):** exibe os ícones oficiais de **Claude** (com índice `1`/`2` para múltiplas contas), **OpenAI / Codex** e **Antigravity** ao lado do percentual em tempo real — também configurável para micro-barras ou texto compacto.
- **Alerta amarelo configurável:** destaque automático em amarelo quando o saldo restante cai até o limiar escolhido (`5%`, `10%`, `15%` ou `20%` restante, padrão `20%`) e vermelho quando crítico/esgotado.
- **Banco de reset semanal (*Reset Bank*):** exibe automaticamente os créditos de reset manual reportados pela conta (`resetCredits`, incluindo validade quando disponível).
- **Window Pace Tick:** marcador vertical fino sobre cada barra indicando quanto tempo da janela (`5h` ou `7d`) já passou — permite identificar em 1 segundo se o consumo está dentro ou acima do ritmo até o reset.
- **Painel flutuante compacto + Popover:** acompanhe múltiplas contas com rolagem automática em telas menores, botão de fixar sempre no topo (*pin*), modo compacto/detalhado e alternância `% Restante` / `% Usado`.
- **Multilíngue automático (EN / PT / ES):** acompanha automaticamente o idioma do macOS (`English`, `Português`, `Español`), com opção de troca manual no menu do rodapé.
- **Aba `7 dias`:** totais de tokens, equivalente de API, economia de cache, barras diárias (UTC) e divisão por provedor.

## Comportamento documentado & privacidade
- **Sem chamadas de rede próprias:** o código Swift do QuotaBar não importa `URLSession` e não faz requisições diretas a `claude.ai`, `chatgpt.com` ou APIs internas de provedores.
- **Sem leitura de credenciais:** o app não lê cookies do navegador, Keychain, tokens OAuth ou arquivos de sessão privados, e executa subprocessos com ambiente sanitizado (allowlist).
- **Apenas CLIs oficiais locais:**
  - **Padrão:** invoca somente `t3 usage limits` (que, conforme [documentado pelo T3 Code](https://t3.codes/docs/usage#read-usage-from-the-cli), lê o cache local do servidor sem disparar refresh no provedor nem consumir resets) e `t3 usage tokens` (estatísticas locais de 7 dias).
  - **Fallback opcional (desativado por padrão):** se habilitado explicitamente no menu do rodapé e o servidor local do T3 estiver offline, pode consultar o subcomando oficial somente leitura `agy usage --json` ([documentação do Antigravity CLI](https://antigravity.google/docs/cli/commands/usage/)).

## Requisitos
- macOS 14+ (Sonoma ou superior)
- Swift 6 / Xcode Command Line Tools
- [T3 Code](https://t3.codes) em execução localmente (ou `agy` CLI autenticado caso habilite o fallback opcional)

## Como compilar e executar

```bash
# Rodar testes unitários (incluindo regressão de subprocessos, parsers e thresholds)
swift test

# Compilar, assinar e empacotar dist/QuotaBar.app (com ícone nativo .icns)
./scripts/bundle-app.sh

# Abrir o app
open dist/QuotaBar.app
```

Para instalar na pasta `/Applications`:

```bash
cp -R dist/QuotaBar.app /Applications/
```

## Arquitetura
- `Sources/QuotaBarCore`: modelos (`Sendable`), executor assíncrono não bloqueante de subprocessos (`SubprocessRunner` com drenagem concorrente de `stdout`/`stderr`, limite de bytes, `SIGTERM → SIGKILL` e cancelamento cooperativo), parsers JSON, cálculo de ritmo e formatadores.
- `Sources/QuotaBar`: app nativo SwiftUI + AppKit (`NSStatusItem`, `NSPopover`, `NSPanel` flutuante, logos vetoriais oficiais em SwiftUI `Path`, suspensão do timer quando oculto e refresh ao acordar do sleep).
- `Tests/QuotaBarCoreTests`: suite de testes unitários com Swift Testing.

## Licença
[MIT](LICENSE)
