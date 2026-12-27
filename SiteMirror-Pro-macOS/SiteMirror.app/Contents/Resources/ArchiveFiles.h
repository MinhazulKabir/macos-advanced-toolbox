#ifndef SITEMIRROR_ARCHIVE_FILES_H
#define SITEMIRROR_ARCHIVE_FILES_H
#include <stdint.h>
#include <stddef.h>

/* A review holds the chosen directory open across the confirmation dialog.
   Paths under it are never followed or recursively removed. */
void *sm_begin(const char *parent, const char *folder);
const void *sm_manifest(void *review);
size_t sm_manifest_size(void *review);
int sm_compact(void *review);
int sm_allow(void *review, const char *leaf);
int sm_review(void *review);
int sm_unchanged(void *review);
size_t sm_count(void *review);
int64_t sm_bytes(void *review);
int sm_delete_confirmed(void *review);
void sm_end(void *review);
#endif
