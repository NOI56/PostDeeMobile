import { writeFile } from 'node:fs/promises';

import { buildLegalDocuments, generatedModulePath, renderGeneratedModule } from './legalPagesSource.js';

// Regenerates src/modules/legal/legalDocuments.generated.ts after the Privacy
// Policy or Terms Markdown in docs/ changes: npm run legal:generate
const documents = await buildLegalDocuments();
await writeFile(generatedModulePath, renderGeneratedModule(documents), 'utf8');
console.log(`Wrote ${documents.length} legal pages to ${generatedModulePath}`);
