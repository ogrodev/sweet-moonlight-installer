<script lang="ts">
  import { appState, canBeHost } from '$lib/stores/appState';

  $: canHost = $canBeHost;

  function selectOption(action: string) {
    switch (action) {
      case 'HOST':
        appState.update(s => ({ ...s, currentView: 'host-setup', isHost: true }));
        break;
      case 'CLIENT':
        appState.update(s => ({ ...s, currentView: 'client-setup', isHost: false }));
        break;
      case 'DISABLE_UPDATES':
        appState.update(s => ({ ...s, currentView: 'nvidia-updates' }));
        break;
      case 'ZEROTIER_JOIN':
        appState.update(s => ({ ...s, currentView: 'zerotier' }));
        break;
      case 'UNINSTALL':
        appState.update(s => ({ ...s, currentView: 'uninstall' }));
        break;
      case 'EXIT':
        exitApp();
        break;
    }
  }

  async function exitApp() {
    try {
      const { exit } = await import('@tauri-apps/api/process');
      await exit(0);
    } catch {
      window.close();
    }
  }

  // Calculate option numbers dynamically
  $: options = [
    { action: 'HOST', label: 'Configurar como HOST', description: 'Receber conexoes Moonlight', color: 'green', disabled: !canHost, disabledReason: 'GPU NVIDIA nao detectada' },
    { action: 'CLIENT', label: 'Configurar como CLIENT', description: 'Somente conectar em outros PCs', color: 'yellow', disabled: false },
    { action: 'DISABLE_UPDATES', label: 'Desativar updates NVIDIA', description: 'Bloquear atualizacoes automaticas', color: 'magenta', disabled: false },
    { action: 'ZEROTIER_JOIN', label: 'Entrar em rede ZeroTier', description: 'Conectar a uma nova rede VPN', color: 'cyan', disabled: false },
  ];

  $: enabledOptions = options.filter(o => !o.disabled);
</script>

<div class="menu-container animate-slide-in">
  <h2>Menu Principal</h2>

  <div class="options-grid">
    {#each options as option, i}
      {#if option.disabled}
        <button class="menu-option disabled" disabled>
          <span class="number">-</span>
          <div class="option-content">
            <span class="label">{option.label}</span>
            <span class="description">{option.disabledReason}</span>
          </div>
        </button>
      {:else}
        {@const enabledIndex = enabledOptions.findIndex(o => o.action === option.action)}
        <button
          class="menu-option"
          style="--option-color: var(--accent-{option.color})"
          on:click={() => selectOption(option.action)}
        >
          <span class="number">{enabledIndex + 1}</span>
          <div class="option-content">
            <span class="label">{option.label}</span>
            <span class="description">{option.description}</span>
          </div>
        </button>
      {/if}
    {/each}
  </div>

  <div class="footer-section">
    <button class="btn btn-danger-outline" on:click={() => selectOption('UNINSTALL')}>
      Desinstalar Aplicativos
    </button>
    <button class="btn btn-secondary" on:click={() => selectOption('EXIT')}>
      Sair
    </button>
  </div>
</div>

<style>
  .menu-container {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-lg);
    max-width: 650px;
    margin: 0 auto;
  }

  h2 {
    text-align: center;
    margin-bottom: var(--spacing-sm);
  }

  .options-grid {
    display: grid;
    grid-template-columns: repeat(2, 1fr);
    gap: var(--spacing-md);
  }

  .menu-option {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: var(--spacing-sm);
    padding: var(--spacing-lg);
    background: var(--bg-secondary);
    border: 2px solid var(--border-subtle);
    border-radius: var(--radius-lg);
    cursor: pointer;
    transition: all 0.2s ease;
    text-align: center;
    min-height: 120px;
  }

  .menu-option:hover:not(.disabled) {
    background: var(--bg-hover);
    border-color: var(--option-color, var(--accent-green));
    transform: translateY(-4px);
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.3);
  }

  .menu-option.disabled {
    opacity: 0.5;
    cursor: not-allowed;
  }

  .number {
    display: flex;
    align-items: center;
    justify-content: center;
    width: 40px;
    height: 40px;
    background: var(--option-color, var(--accent-green));
    border-radius: var(--radius-md);
    font-weight: 700;
    font-size: 1.1rem;
    color: var(--bg-primary);
    flex-shrink: 0;
  }

  .menu-option.disabled .number {
    background: var(--text-muted);
  }

  .option-content {
    display: flex;
    flex-direction: column;
    gap: 4px;
  }

  .label {
    font-weight: 600;
    font-size: 0.95rem;
    color: var(--text-primary);
  }

  .description {
    font-size: 0.8rem;
    color: var(--text-secondary);
  }

  .footer-section {
    display: flex;
    justify-content: center;
    gap: var(--spacing-md);
    margin-top: var(--spacing-md);
    padding-top: var(--spacing-md);
    border-top: 1px solid var(--border-subtle);
  }

  .btn-danger-outline {
    background: transparent;
    border: 1px solid var(--accent-red);
    color: var(--accent-red);
  }

  .btn-danger-outline:hover {
    background: var(--accent-red);
    color: white;
  }
</style>
