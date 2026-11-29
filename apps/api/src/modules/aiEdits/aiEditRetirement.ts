import type { Router } from 'express';

// AI video editing was removed from the app and its code deleted. Older app
// versions may still call /ai-edits/*, so every method and path answers 410
// without reaching any paid provider.
export const registerRetiredAiEditRoutes = (router: Router) => {
  router.use('/ai-edits', (_request, response) => {
    response.status(410).json({
      status: 'error',
      code: 'AI_EDITING_RETIRED',
      message: 'AI video editing is no longer available.'
    });
  });
};
