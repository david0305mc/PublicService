import { existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const root = new URL('../',import.meta.url);
const local = fileURLToPath(new URL(process.platform === 'win32' ? '.venv/Scripts/python.exe' : '.venv/bin/python',root));
const executable = existsSync(local) ? local : process.platform === 'win32' ? 'python' : 'python3';
const result = spawnSync(executable, process.argv.slice(2), { cwd:root, stdio:'inherit' });
if (result.error) console.error('Python을 찾을 수 없습니다. LOCAL_SETUP.md를 확인하세요.');
process.exit(result.status ?? 1);
