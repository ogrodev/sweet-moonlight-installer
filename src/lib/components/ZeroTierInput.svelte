<script lang="ts">
  import { createEventDispatcher } from 'svelte';

  export let value: string = '';
  export let disabled: boolean = false;

  const dispatch = createEventDispatcher<{ submit: string }>();

  let error: string | null = null;

  function validateNetworkId(id: string): boolean {
    return /^[a-fA-F0-9]{16}$/.test(id);
  }

  function handleInput(event: Event) {
    const input = event.target as HTMLInputElement;
    value = input.value.toLowerCase().replace(/[^a-f0-9]/g, '').slice(0, 16);
    error = null;
  }

  function handleSubmit() {
    if (!validateNetworkId(value)) {
      error = 'O Network ID deve ter 16 caracteres hexadecimais';
      return;
    }
    dispatch('submit', value);
  }

  function handleKeydown(event: KeyboardEvent) {
    if (event.key === 'Enter' && !disabled) {
      handleSubmit();
    }
  }
</script>

<div class="zerotier-input-container">
  <label for="network-id">Network ID do ZeroTier</label>
  <p class="help-text">Digite o codigo de 16 caracteres hexadecimais da sua rede</p>

  <div class="input-row">
    <input
      id="network-id"
      type="text"
      bind:value
      on:input={handleInput}
      on:keydown={handleKeydown}
      placeholder="Ex: 41d49af6c23794a2"
      maxlength="16"
      {disabled}
      class:error={error}
    />
    <button
      class="btn btn-primary"
      on:click={handleSubmit}
      disabled={value.length !== 16 || disabled}
    >
      Conectar
    </button>
  </div>

  <div class="char-count" class:valid={value.length === 16}>
    {value.length}/16
  </div>

  {#if error}
    <p class="error-text">{error}</p>
  {/if}
</div>

<style>
  .zerotier-input-container {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-sm);
  }

  label {
    font-weight: 600;
    color: var(--text-primary);
  }

  .help-text {
    font-size: 0.85rem;
    color: var(--text-secondary);
    margin-bottom: var(--spacing-sm);
  }

  .input-row {
    display: flex;
    gap: var(--spacing-md);
  }

  input {
    flex: 1;
    text-transform: lowercase;
  }

  input.error {
    border-color: var(--accent-red);
  }

  .char-count {
    font-size: 0.8rem;
    color: var(--text-muted);
    text-align: right;
    font-family: 'Consolas', monospace;
  }

  .char-count.valid {
    color: var(--accent-green);
  }

  .error-text {
    font-size: 0.85rem;
    color: var(--accent-red);
  }
</style>
