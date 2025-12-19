<script lang="ts">
  import { createEventDispatcher } from 'svelte';
  import { appState } from '$lib/stores/appState';
  import ZeroTierInput from './ZeroTierInput.svelte';

  const dispatch = createEventDispatcher();

  type Phase = 'input' | 'checking' | 'installing' | 'joining' | 'complete';

  let phase: Phase = 'input';
  let networkId = '';
  let deviceId: string | null = null;
  let error: string | null = null;
  let ztInstalled = false;

  async function handleNetworkIdSubmit(event: CustomEvent<string>) {
    networkId = event.detail;
    phase = 'checking';
    error = null;

    try {
      const { invoke } = await import('@tauri-apps/api/tauri');

      // Check if ZeroTier is installed
      ztInstalled = await invoke<boolean>('check_existing_installation', {
        executablePath: 'C:\\Program Files (x86)\\ZeroTier\\One\\zerotier-one_x64.exe'
      });

      if (!ztInstalled) {
        phase = 'installing';
        await installZeroTier();
      } else {
        phase = 'joining';
        await joinNetwork();
      }
    } catch (err) {
      error = String(err);
      phase = 'input';
    }
  }

  async function installZeroTier() {
    try {
      const { invoke } = await import('@tauri-apps/api/tauri');

      const destPath = `${await invoke<string>('get_temp_path')}\\MoonlightSetup\\ZeroTierOne.msi`;

      await invoke('download_installer', {
        name: 'ZeroTier',
        url: 'https://download.zerotier.com/RELEASES/1.14.2/dist/ZeroTier%20One.msi',
        destPath
      });

      const result = await invoke<{ success: boolean; error_message: string | null }>('install_software', {
        name: 'ZeroTier',
        installerPath: destPath,
        arguments: ['/quiet', '/norestart']
      });

      if (!result.success) {
        throw new Error(result.error_message || 'Instalacao falhou');
      }

      phase = 'joining';
      await joinNetwork();
    } catch (err) {
      error = `Erro ao instalar ZeroTier: ${err}`;
      phase = 'input';
    }
  }

  async function joinNetwork() {
    try {
      const { invoke } = await import('@tauri-apps/api/tauri');

      const cliPath = await invoke<string | null>('find_zerotier_cli');
      if (!cliPath) {
        throw new Error('ZeroTier CLI nao encontrado');
      }

      const result = await invoke<{ success: boolean; device_id: string | null; message: string }>('join_zerotier_network', {
        cliPath,
        networkId
      });

      if (result.success) {
        deviceId = result.device_id;
        appState.setZeroTierInfo(networkId, deviceId || undefined);
        phase = 'complete';
      } else {
        throw new Error(result.message || 'Falha ao entrar na rede');
      }
    } catch (err) {
      error = `Erro ao entrar na rede: ${err}`;
      phase = 'input';
    }
  }
</script>

<div class="zerotier-container animate-slide-in">
  <div class="header">
    <button class="back-btn" on:click={() => dispatch('back')} disabled={phase !== 'input' && phase !== 'complete'}>
      ← Voltar
    </button>
    <h2>Entrar em Rede ZeroTier</h2>
  </div>

  {#if phase === 'input'}
    <div class="content">
      <p class="description">
        Digite o Network ID da rede ZeroTier que deseja conectar.
      </p>

      {#if error}
        <div class="error-box">
          <span class="icon">✗</span>
          {error}
        </div>
      {/if}

      <ZeroTierInput on:submit={handleNetworkIdSubmit} />
    </div>

  {:else if phase === 'checking'}
    <div class="content center">
      <div class="loading-spinner"></div>
      <p>Verificando instalacao do ZeroTier...</p>
    </div>

  {:else if phase === 'installing'}
    <div class="content center">
      <div class="loading-spinner"></div>
      <p>Instalando ZeroTier...</p>
    </div>

  {:else if phase === 'joining'}
    <div class="content center">
      <div class="loading-spinner"></div>
      <p>Conectando a rede {networkId}...</p>
    </div>

  {:else if phase === 'complete'}
    <div class="content">
      <div class="success-box">
        <span class="icon">✓</span>
        <div>
          <strong>Conectado com sucesso!</strong>
          <p>Rede: {networkId}</p>
          {#if deviceId}
            <p>ID do dispositivo: <code>{deviceId}</code></p>
          {/if}
        </div>
      </div>

      <div class="warning-box">
        <span class="icon">!</span>
        <div>
          <strong>Acao necessaria:</strong>
          <p>Acesse <a href="https://my.zerotier.com" target="_blank">my.zerotier.com</a> e autorize este dispositivo na sua rede.</p>
        </div>
      </div>

      <button class="btn btn-primary" on:click={() => dispatch('back')}>
        Voltar ao Menu
      </button>
    </div>
  {/if}
</div>

<style>
  .zerotier-container {
    max-width: 500px;
    margin: 0 auto;
  }

  .header {
    display: flex;
    align-items: center;
    gap: var(--spacing-md);
    margin-bottom: var(--spacing-lg);
  }

  .back-btn {
    background: none;
    border: none;
    color: var(--text-secondary);
    cursor: pointer;
    font-size: 1rem;
    padding: var(--spacing-sm);
  }

  .back-btn:hover:not(:disabled) {
    color: var(--accent-cyan);
  }

  .back-btn:disabled {
    opacity: 0.5;
    cursor: not-allowed;
  }

  .content {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-lg);
  }

  .content.center {
    align-items: center;
    justify-content: center;
    min-height: 200px;
  }

  .description {
    color: var(--text-secondary);
  }

  .success-box, .warning-box, .error-box {
    display: flex;
    gap: var(--spacing-md);
    padding: var(--spacing-md);
    border-radius: var(--radius-md);
  }

  .success-box {
    background: rgba(118, 185, 0, 0.1);
    border: 1px solid var(--accent-green);
  }

  .success-box .icon {
    color: var(--accent-green);
    font-size: 1.5rem;
  }

  .warning-box {
    background: rgba(255, 204, 0, 0.1);
    border: 1px solid var(--accent-yellow);
  }

  .warning-box .icon {
    color: var(--accent-yellow);
    font-size: 1.5rem;
  }

  .error-box {
    background: rgba(255, 68, 68, 0.1);
    border: 1px solid var(--accent-red);
    color: var(--accent-red);
  }

  .error-box .icon {
    font-size: 1.2rem;
  }

  code {
    background: var(--bg-secondary);
    padding: 2px 6px;
    border-radius: var(--radius-sm);
    font-family: 'Consolas', monospace;
  }

  a {
    color: var(--accent-cyan);
  }

  .loading-spinner {
    width: 48px;
    height: 48px;
    border: 3px solid var(--border-subtle);
    border-top-color: var(--accent-green);
    border-radius: 50%;
    animation: spin 1s linear infinite;
  }

  @keyframes spin {
    to { transform: rotate(360deg); }
  }
</style>
