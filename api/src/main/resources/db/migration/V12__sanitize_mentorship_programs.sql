-- V10 contains a synthetic catalog with unverified contact details.
-- Keep the seed rows for auditability but do not publish them as real programs.
UPDATE mentorship_schema.mentorship_programs
SET is_active = false,
    website_url = NULL,
    contact_email = NULL,
    updated_at = NOW()
WHERE program_id IN (
    'MPR-001', 'MPR-002', 'MPR-003', 'MPR-004', 'MPR-005', 'MPR-006',
    'MPR-007', 'MPR-008', 'MPR-009', 'MPR-010', 'MPR-011', 'MPR-012',
    'MPR-013', 'MPR-014', 'MPR-015', 'MPR-016', 'MPR-017', 'MPR-018',
    'MPR-019', 'MPR-020', 'MPR-021', 'MPR-022', 'MPR-023', 'MPR-024',
    'MPR-025', 'MPR-026'
);
