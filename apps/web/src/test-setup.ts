import '@testing-library/jest-dom/vitest';

import { configure } from '@testing-library/react';

// findBy and waitFor give up after 1 s by default, which is too short when the machine is busy.
configure({ asyncUtilTimeout: 5000 });
