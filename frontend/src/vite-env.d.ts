
/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_DEAL_ADDRESS: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}

interface Window {
  ethereum?: {
    request: (args: {
      method: string;
      params?: unknown[];
    }) => Promise<any>;
    on: (event: string, handler: (...args: any[]) => void) => void;
    removeListener: (
      event: string,
      handler: (...args: any[]) => void
    ) => void;
  };
}
