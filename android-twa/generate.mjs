import { TwaManifest, TwaGenerator, ConsoleLog } from '@bubblewrap/core';
import * as crypto from 'crypto';
import * as fs from 'fs';
import * as path from 'path';

const dir = process.cwd();
const manifestFile = path.join(dir, 'twa-manifest.json');
const twaManifest = await TwaManifest.fromFile(manifestFile);

const generator = new TwaGenerator();
await generator.removeTwaProject(dir);
await generator.createTwaProject(dir, twaManifest, new ConsoleLog('generate'), () => {});

const contents = await fs.promises.readFile(manifestFile);
const sum = crypto.createHash('sha1').update(contents).digest('hex');
await fs.promises.writeFile(path.join(dir, 'manifest-checksum.txt'), sum);

console.log('Project generated, checksum written.');
