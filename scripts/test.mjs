import { readdirSync } from 'node:fs';
import { spawnSync } from 'node:child_process';

// Windows shells do not expand tests/*.test.mjs. Pass explicit file paths.
const root = new URL('../', import.meta.url);
const files = readdirSync(new URL('tests/', root)).filter(file => file.endsWith('.test.mjs')).map(file => `tests/${file}`);
const result = spawnSync(process.execPath, ['--import','./tests/content-setup.mjs','--test', ...files], { cwd:root, stdio:'inherit' });
process.exit(result.status ?? 1);
