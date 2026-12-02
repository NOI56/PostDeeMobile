import { mkdir, copyFile, readdir } from 'node:fs/promises';
const source = new URL('../src/modules/admin/web/', import.meta.url);
const destination = new URL('../dist/modules/admin/web/', import.meta.url);
await mkdir(destination, { recursive: true });
// The page plus every asset the console serves (admin.js, admin.css, admin-<name>.js/.css).
const served = /^(admin\.html|admin(-[a-z]+)?\.(js|css))$/;
for (const name of (await readdir(source)).filter(name => served.test(name))) {
  await copyFile(new URL(name, source), new URL(name, destination));
}
