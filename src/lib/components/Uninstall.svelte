<script lang="ts">
  import { createEventDispatcher, onMount } from 'svelte';
  import StatusBadge from './StatusBadge.svelte';

  const dispatch = createEventDispatcher();

  type UninstallStatus = 'pending' | 'uninstalling' | 'uninstalled' | 'failed';

  interface AppToUninstall {
    name: string;
    status: UninstallStatus;
    message?: string;
  }

  let phase: 'checking' | 'confirm' | 'uninstalling' | 'complete' = 'checking';
  let installedApps: string[] = [];
  let appsToUninstall: AppToUninstall[] = [];
  let currentApp = 0;

  onMount(async () => {
    await checkInstalledApps();
  });

  async function checkInstalledApps() {
    try {
      const { invoke } = await import('@tauri-apps/api/tauri');
      installedApps = await invoke<string[]>('get_installed_apps');

      if (installedApps.length === 0) {
        phase = 'complete';
      } else {
        appsToUninstall = installedApps.map(name => ({
          name,
          status: 'pending' as UninstallStatus
        }));
        phase = 'confirm';
      }
    } catch (error) {
      console.error('Error checking installed apps:', error);
      // Dev mode fallback
      installedApps = ['ZeroTier One', 'Moonlight', 'NVIDIA GeForce Experience'];
      appsToUninstall = installedApps.map(name => ({
        name,
        status: 'pending' as UninstallStatus
      }));
      phase = 'confirm';
    }
  }

  async function startUninstall() {
    phase = 'uninstalling';

    try {
      const { invoke } = await import('@tauri-apps/api/tauri');

      for (let i = 0; i < appsToUninstall.length; i++) {
        currentApp = i;
        appsToUninstall[i].status = 'uninstalling';
        appsToUninstall = appsToUninstall;

        try {
          const result = await invoke<{ app_name: string; success: boolean; message: string }>(
            'uninstall_app',
            { appName: appsToUninstall[i].name }
          );

          appsToUninstall[i].status = result.success ? 'uninstalled' : 'failed';
          appsToUninstall[i].message = result.message;
        } catch (error) {
          appsToUninstall[i].status = 'failed';
          appsToUninstall[i].message = String(error);
        }

        appsToUninstall = appsToUninstall;

        // Small delay between uninstalls
        await new Promise(resolve => setTimeout(resolve, 1000));
      }
    } catch (error) {
      console.error('Uninstall error:', error);
    }

    phase = 'complete';
  }

  function getStatusForBadge(status: UninstallStatus): 'pending' | 'uninstalling' | 'uninstalled' | 'failed' {
    return status;
  }
</script>

<div class="uninstall-container animate-slide-in">
  <button class="back-button" on:click={() => dispatch('back')}>
    ← Voltar
  </button>

  <h2>Desinstalar Aplicativos</h2>

  {#if phase === 'checking'}
    <div class="phase-content">
      <div class="loading-spinner"></div>
      <p>Verificando aplicativos instalados...</p>
    </div>
  {:else if phase === 'confirm'}
    <div class="phase-content">
      <p class="warning-text">Os seguintes aplicativos serao desinstalados:</p>

      <div class="apps-list">
        {#each appsToUninstall as app}
          <div class="app-item">
            <span class="app-icon">•</span>
            <span class="app-name">{app.name}</span>
          </div>
        {/each}
      </div>

      <div class="warning-box">
        <span class="warning-icon">⚠</span>
        <p>Esta acao nao pode ser desfeita. Certifique-se de que deseja remover estes aplicativos.</p>
      </div>

      <div class="button-group">
        <button class="btn btn-secondary" on:click={() => dispatch('back')}>
          Cancelar
        </button>
        <button class="btn btn-danger" on:click={startUninstall}>
          Desinstalar Todos
        </button>
      </div>
    </div>
  {:else if phase === 'uninstalling'}
    <div class="phase-content">
      <p>Desinstalando aplicativos...</p>

      <div class="status-list">
        {#each appsToUninstall as app}
          <StatusBadge
            status={getStatusForBadge(app.status)}
            name={app.name}
            error={app.status === 'failed' ? app.message : undefined}
          />
        {/each}
      </div>
    </div>
  {:else if phase === 'complete'}
    <div class="phase-content">
      {#if installedApps.length === 0}
        <div class="success-icon">✓</div>
        <p class="success-text">Nenhum aplicativo encontrado para desinstalar.</p>
      {:else}
        <div class="success-icon">✓</div>
        <p class="success-text">Processo de desinstalacao concluido!</p>

        <div class="status-list">
          {#each appsToUninstall as app}
            <StatusBadge
              status={getStatusForBadge(app.status)}
              name={app.name}
              error={app.status === 'failed' ? app.message : undefined}
            />
          {/each}
        </div>
      {/if}

      <button class="btn btn-primary" on:click={() => dispatch('back')}>
        Voltar ao Menu
      </button>
    </div>
  {/if}
</div>

<style>
  .uninstall-container {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-lg);
    max-width: 600px;
    margin: 0 auto;
  }

  .back-button {
    align-self: flex-start;
    background: none;
    border: none;
    color: var(--text-secondary);
    cursor: pointer;
    font-size: 0.9rem;
    padding: var(--spacing-sm);
    transition: color 0.2s;
  }

  .back-button:hover {
    color: var(--accent-cyan);
  }

  h2 {
    text-align: center;
    color: var(--accent-red);
  }

  .phase-content {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: var(--spacing-lg);
    text-align: center;
  }

  .loading-spinner {
    width: 48px;
    height: 48px;
    border: 3px solid var(--border-subtle);
    border-top-color: var(--accent-red);
    border-radius: 50%;
    animation: spin 1s linear infinite;
  }

  @keyframes spin {
    to { transform: rotate(360deg); }
  }

  .warning-text {
    color: var(--text-secondary);
    font-size: 1.1rem;
  }

  .apps-list {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-sm);
    width: 100%;
    max-width: 400px;
  }

  .app-item {
    display: flex;
    align-items: center;
    gap: var(--spacing-md);
    padding: var(--spacing-md);
    background: var(--bg-secondary);
    border: 1px solid var(--border-subtle);
    border-radius: var(--radius-md);
  }

  .app-icon {
    color: var(--accent-red);
    font-size: 1.5rem;
  }

  .app-name {
    font-weight: 500;
    color: var(--text-primary);
  }

  .warning-box {
    display: flex;
    align-items: flex-start;
    gap: var(--spacing-md);
    padding: var(--spacing-md);
    background: rgba(255, 107, 107, 0.1);
    border: 1px solid var(--accent-red);
    border-radius: var(--radius-md);
    max-width: 400px;
  }

  .warning-icon {
    font-size: 1.5rem;
    color: var(--accent-red);
  }

  .warning-box p {
    color: var(--text-secondary);
    font-size: 0.9rem;
    text-align: left;
    margin: 0;
  }

  .button-group {
    display: flex;
    gap: var(--spacing-md);
    margin-top: var(--spacing-md);
  }

  .btn-danger {
    background: var(--accent-red);
    color: white;
  }

  .btn-danger:hover {
    background: #e55555;
  }

  .status-list {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-sm);
    width: 100%;
    max-width: 500px;
  }

  .success-icon {
    width: 64px;
    height: 64px;
    display: flex;
    align-items: center;
    justify-content: center;
    background: var(--accent-green);
    border-radius: 50%;
    font-size: 2rem;
    color: var(--bg-primary);
  }

  .success-text {
    font-size: 1.2rem;
    color: var(--text-primary);
  }
</style>
