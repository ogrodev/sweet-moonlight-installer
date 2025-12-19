<script lang="ts">
  import { createEventDispatcher } from 'svelte';
  import { appState, hasErrors } from '$lib/stores/appState';

  const dispatch = createEventDispatcher();

  $: state = $appState;
  $: showErrors = $hasErrors;
</script>

<div class="report-container animate-slide-in">
  <h2>Relatorio de Instalacao</h2>

  <!-- Installation Status -->
  <section class="section">
    <h3>Status dos Componentes</h3>
    <div class="status-list">
      {#each Object.entries(state.installers) as [name, info]}
        <div class="status-item">
          <span class="status-icon" class:success={info.status === 'completed'} class:error={info.status === 'failed'} class:skipped={info.status === 'skipped'}>
            {#if info.status === 'completed'}✓{:else if info.status === 'failed'}✗{:else}→{/if}
          </span>
          <span class="status-name">{name}</span>
          <span class="status-label" class:success={info.status === 'completed'} class:error={info.status === 'failed'} class:skipped={info.status === 'skipped'}>
            {#if info.status === 'completed'}Instalado
            {:else if info.status === 'failed'}Falhou
            {:else if info.status === 'skipped'}Pulado
            {:else}Pendente{/if}
          </span>
        </div>
        {#if info.error}
          <p class="error-detail">{info.error}</p>
        {/if}
      {/each}
    </div>
  </section>

  <!-- Errors Section -->
  {#if showErrors}
    <section class="section errors">
      <h3>Erros Encontrados</h3>
      <ul class="error-list">
        {#each state.errors as error}
          <li>{error}</li>
        {/each}
      </ul>
    </section>
  {/if}

  <!-- Manual Steps -->
  <section class="section">
    <h3>Passos Manuais Necessarios</h3>

    <div class="step-card">
      <div class="step-number">1</div>
      <div class="step-content">
        <h4>ZeroTier - Autorizar Dispositivo</h4>
        <ul>
          <li>Acesse: <a href="https://my.zerotier.com" target="_blank">my.zerotier.com</a></li>
          <li>Faca login na sua conta</li>
          <li>Va em 'Networks' e selecione sua rede</li>
          <li>Role ate 'Members' e autorize este dispositivo</li>
          {#if state.zeroTierDeviceId}
            <li class="highlight">ID deste dispositivo: <code>{state.zeroTierDeviceId}</code></li>
          {/if}
        </ul>
      </div>
    </div>

    {#if state.isHost}
      <div class="step-card">
        <div class="step-number">2</div>
        <div class="step-content">
          <h4>GeForce Experience - Configurar GameStream</h4>
          <ul>
            <li>Abra o GeForce Experience</li>
            <li>Faca login com sua conta NVIDIA</li>
            <li>Va em Configuracoes (icone de engrenagem)</li>
            <li>Aba 'SHIELD' → Ative 'GameStream'</li>
            <li>Clique em 'Adicionar' e navegue ate:</li>
            <li class="highlight"><code>C:\Windows\System32\mstsc.exe</code></li>
            <li>Adicione a lista de jogos</li>
          </ul>
        </div>
      </div>
    {:else}
      <div class="step-card">
        <div class="step-number">2</div>
        <div class="step-content">
          <h4>Moonlight - Testar Conexao</h4>
          <ul>
            <li>Abra o Moonlight</li>
            <li>O PC Host deve aparecer automaticamente</li>
            <li>Clique no PC Host e digite o PIN mostrado</li>
            <li>No PC Host, confirme o PIN no GeForce Experience</li>
          </ul>
        </div>
      </div>
    {/if}
  </section>

  <div class="actions">
    <button class="btn btn-primary" on:click={() => dispatch('back')}>
      Voltar ao Menu
    </button>
  </div>
</div>

<style>
  .report-container {
    max-width: 650px;
    margin: 0 auto;
  }

  h2 {
    text-align: center;
    margin-bottom: var(--spacing-lg);
    color: var(--accent-cyan);
  }

  .section {
    background: var(--bg-secondary);
    border: 1px solid var(--border-subtle);
    border-radius: var(--radius-md);
    padding: var(--spacing-lg);
    margin-bottom: var(--spacing-lg);
  }

  .section.errors {
    border-color: var(--accent-red);
    background: rgba(255, 68, 68, 0.05);
  }

  h3 {
    font-size: 0.9rem;
    text-transform: uppercase;
    letter-spacing: 1px;
    color: var(--text-secondary);
    margin-bottom: var(--spacing-md);
  }

  .status-list {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-sm);
  }

  .status-item {
    display: flex;
    align-items: center;
    gap: var(--spacing-md);
  }

  .status-icon {
    width: 24px;
    height: 24px;
    display: flex;
    align-items: center;
    justify-content: center;
    border-radius: 50%;
    font-size: 0.9rem;
    font-weight: bold;
  }

  .status-icon.success {
    background: rgba(118, 185, 0, 0.2);
    color: var(--accent-green);
  }

  .status-icon.error {
    background: rgba(255, 68, 68, 0.2);
    color: var(--accent-red);
  }

  .status-icon.skipped {
    background: rgba(255, 255, 255, 0.1);
    color: var(--text-muted);
  }

  .status-name {
    flex: 1;
    font-weight: 500;
  }

  .status-label {
    font-size: 0.85rem;
    padding: 2px 8px;
    border-radius: var(--radius-sm);
  }

  .status-label.success {
    background: rgba(118, 185, 0, 0.2);
    color: var(--accent-green);
  }

  .status-label.error {
    background: rgba(255, 68, 68, 0.2);
    color: var(--accent-red);
  }

  .status-label.skipped {
    background: rgba(255, 255, 255, 0.1);
    color: var(--text-muted);
  }

  .error-detail {
    font-size: 0.85rem;
    color: var(--accent-red);
    margin-left: 40px;
    margin-top: var(--spacing-xs);
  }

  .error-list {
    list-style: disc;
    padding-left: var(--spacing-lg);
    color: var(--accent-red);
  }

  .error-list li {
    margin-bottom: var(--spacing-xs);
  }

  .step-card {
    display: flex;
    gap: var(--spacing-md);
    padding: var(--spacing-md);
    background: var(--bg-tertiary);
    border-radius: var(--radius-md);
    margin-bottom: var(--spacing-md);
  }

  .step-number {
    width: 32px;
    height: 32px;
    display: flex;
    align-items: center;
    justify-content: center;
    background: var(--accent-yellow);
    color: var(--bg-primary);
    border-radius: 50%;
    font-weight: bold;
    flex-shrink: 0;
  }

  .step-content h4 {
    color: var(--text-primary);
    margin-bottom: var(--spacing-sm);
  }

  .step-content ul {
    list-style: none;
    padding: 0;
  }

  .step-content li {
    color: var(--text-secondary);
    margin-bottom: var(--spacing-xs);
    padding-left: var(--spacing-md);
    position: relative;
  }

  .step-content li::before {
    content: "•";
    position: absolute;
    left: 0;
    color: var(--accent-cyan);
  }

  .step-content li.highlight {
    color: var(--accent-cyan);
  }

  code {
    background: var(--bg-secondary);
    padding: 2px 6px;
    border-radius: var(--radius-sm);
    font-family: 'Consolas', monospace;
    font-size: 0.9em;
  }

  a {
    color: var(--accent-cyan);
    text-decoration: none;
  }

  a:hover {
    text-decoration: underline;
  }

  .actions {
    display: flex;
    justify-content: center;
  }
</style>
