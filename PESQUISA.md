# Pesquisa: o que otimiza um PC para CS2

Feita em 28/12/2026, com um PC de Ryzen 5000, GeForce RTX e Windows 11 como referência.

## Quanto confiar

A maior parte do que existe na internet sobre "tweaks" é de sites que vendem otimizadores e não mostram medição. Dei peso maior a Valve, Microsoft e testes com números. Três pontos fracos:

- As páginas oficiais do FACEIT bloquearam a leitura automática. O que está aqui sobre TPM, Secure Boot, IOMMU e VBS vem de dois guias de terceiros que concordam entre si.
- A página da Gigabyte também bloqueou. As versões de BIOS vieram do resumo de busca. Os caminhos de menu vêm de um guia e de conhecimento geral de placas Gigabyte AM4, não do manual de cada placa.
- Não achei nenhum teste de CS2 com exatamente o processador e a placa de vídeo de referência. Por isso o app tem a página de medição.

## O que entrou

| Ajuste | Evidência | Fonte |
|---|---|---|
| G-Sync + V-Sync + Reflex juntos, ou tudo livre | Recomendação da Valve | [Steam Support](https://help.steampowered.com/en/faqs/view/418E-7A04-B0DA-9032) |
| Otimizações para jogos em janela | Microsoft: reduz latência em DX10/11 em janela | [Microsoft](https://support.microsoft.com/en-us/windows/optimizations-for-windowed-games-in-windows-11-3f006843-2c7e-4ed0-9a5e-f9389e535952) |
| Desligar gravação do Game Bar | Só ajuda se estava gravando | [Frozen Tweaks](https://frozentweaks.com/guides/registry-tweaks-for-gaming) |
| Desligar FSR | Alivia só a placa de vídeo; não resolve limite de processador | [Hone](https://hone.gg/blog/best-cs2-settings-for-fps/) |
| Resizable BAR | Alguns por cento em parte dos jogos; no CS2 média igual e 1% low 6% melhor desligado | [Thour](https://x.com/ThourCS2/status/1986146636557656437), [Club386](https://www.club386.com/resizable-bar-on-or-off/) |
| Plano Equilibrado no Ryzen 5000 | A AMD não instala plano próprio para essa linha | [Linus Tech Tips](https://linustechtips.com/topic/1487575-windows-11-power-plan-and-performance-settings-with-ryzen-5000-and-7000/) |
| Economia de energia da rede | Só relatos, sem medição | [Blur Busters](https://forums.blurbusters.com/viewtopic.php?p=129348) |
| HAGS | Fontes se contradizem: testar | [Microsoft](https://devblogs.microsoft.com/directx/hardware-accelerated-gpu-scheduling/) |

## O que ficou de fora

| Ajuste | Motivo | Fonte |
|---|---|---|
| Desligar Integridade da Memória | CS2 num Ryzen 5 7600X: 398 contra 405 FPS de média; 1% low 167 contra 159, melhor com ela ligada | [Teste da XDA, via WindowsForum](https://windowsforum.com/news/windows-11-memory-integrity-costs-about-2-fps-in-xda-zen-4-tests.445614/) |
| SystemResponsiveness = 0 | Valores abaixo de 10 viram 20, o padrão | [Microsoft](https://learn.microsoft.com/en-us/windows/win32/procthread/multimedia-class-scheduler-service) |
| Programas de timer | Desde o Windows 10 2004 a resolução é por processo | [Microsoft](https://learn.microsoft.com/en-us/windows/win32/api/timeapi/nf-timeapi-timebeginperiod) |
| Win32PrioritySeparation, tarefa Games do MMCSS | Sem efeito ou igual ao padrão | [Jinshi Tweaks](https://jinshitweaks.com/registry-tweaks-that-do-nothing/) |
| Desligar SVM, IOMMU, TPM, Secure Boot | O FACEIT cobra | [HYPERPC](https://hyperpc.ae/company/blog/faceit-iommu-vbs-requirements), [BoostPirate](https://boostpirate.com/guides/faceit-anti-cheat-explained) |
| Limpadores de RAM e de registro | Sem ganho; risco de piorar. Existem no app como opção, desligados e com aviso | Avaliação minha, sem teste medido |

## Onde está o limite

No CS2, o processador costuma ser o limite, e o cache L3 pesa muito. O Ryzen 5 5500, por exemplo, tem 16 MB, metade do 5600. As comparações que achei divergem nos números, mas concordam na direção: um Ryzen com 3D V-Cache no mesmo soquete rende bem mais no CS2 do que qualquer ajuste de software.
