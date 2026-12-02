// UI-only convenience. Every action is re-authorized by the database.
export type AdminRole = 'SUPER_ADMIN' | 'CONTENT_ADMIN' | 'REVIEWER' | 'SUPPORT_ADMIN';

export const can = {
  editContent: (r: AdminRole[]) => r.includes('SUPER_ADMIN') || r.includes('CONTENT_ADMIN'),
  review: (r: AdminRole[]) => r.includes('SUPER_ADMIN') || r.includes('REVIEWER'),
  readContent: (r: AdminRole[]) => r.some((x) => x === 'SUPER_ADMIN' || x === 'CONTENT_ADMIN' || x === 'REVIEWER'),
  support: (r: AdminRole[]) => r.includes('SUPER_ADMIN') || r.includes('SUPPORT_ADMIN'),
  superAdmin: (r: AdminRole[]) => r.includes('SUPER_ADMIN'),
  anyAdmin: (r: AdminRole[]) => r.length > 0,
};

export type Capability = keyof typeof can;
