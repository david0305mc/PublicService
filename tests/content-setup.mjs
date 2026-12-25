// UI regression fixtures are explicit; production does not import authoring banks.
import{readFile}from'node:fs/promises';
import{repository,contentManifest}from'../src/data-browser.js';
const records=[];
for(const c of contentManifest.chunks)records.push(...JSON.parse(await readFile(new URL('../public'+c.path,import.meta.url),'utf8')));
repository.prime(records);
