// Operator tool: lists and releases stale owner operation rows that keep an
// account deletion from finishing. Run from apps/api with DATABASE_URL set to
// the target database; .env files are deliberately not loaded.
//   npm run owner-operations -- list
//   npm run owner-operations -- release --owner <owner id> --confirm
// The logic and its tests live in src/modules/account/ownerOperationsCli.ts.
import { createPrismaClient } from '../src/config/prisma.js';
import type { OwnerOperationAdminDelegate } from '../src/modules/account/ownerOperationReview.js';
import { runOwnerOperationsCli } from '../src/modules/account/ownerOperationsCli.js';

process.exitCode = await runOwnerOperationsCli({
  argv: process.argv.slice(2),
  databaseUrl: process.env.DATABASE_URL,
  openClient: (databaseUrl) => {
    const prisma = createPrismaClient({ databaseUrl, connectionLimit: 1 });
    return {
      delegate: prisma.managedOwnerOperation as unknown as OwnerOperationAdminDelegate,
      close: () => prisma.$disconnect()
    };
  },
  out: (line) => console.log(line),
  err: (line) => console.error(line)
});
