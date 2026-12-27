#if defined(__APPLE__)
#ifndef _DARWIN_C_SOURCE
#define _DARWIN_C_SOURCE 1
#endif
#else
#define _POSIX_C_SOURCE 200809L
#endif
#include "ArchiveFiles.h"
#include <sys/stat.h>
#include <sys/file.h>
#include <fcntl.h>
#include <dirent.h>
#include <errno.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>

#define MANIFEST ".sitemirror-31.json"
#define DIR_FLAGS (O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
#define MAX_NAMES 20003

typedef struct {
    char name[40];
    struct stat atReview;
    int present;
} Member;
typedef struct {
    char *parent, *folder;
    int parentFD, dirFD, reviewed, used;
    struct stat dir, marker;
    unsigned char *json;
    size_t size, length, capacity, count;
    Member *members;
    int64_t total;
} Review;

static int leaf(const char *s) {
    return s && *s && !strchr(s,'/') && !strchr(s,'\n') &&
           strcmp(s,".") && strcmp(s,"..");
}
static int identical(const struct stat *a, const struct stat *b) {
    return a->st_dev == b->st_dev && a->st_ino == b->st_ino;
}
static int same_file(const struct stat *a, const struct stat *b) {
#if defined(__APPLE__)
    int timeOK = a->st_ctimespec.tv_nsec == b->st_ctimespec.tv_nsec &&
                 a->st_ctimespec.tv_sec == b->st_ctimespec.tv_sec;
#else
    int timeOK = a->st_ctim.tv_nsec == b->st_ctim.tv_nsec &&
                 a->st_ctim.tv_sec == b->st_ctim.tv_sec;
#endif
    return timeOK && identical(a,b) && S_ISREG(b->st_mode) &&
           b->st_nlink == 1 && a->st_size == b->st_size;
}
static int attached(Review *r) {
    struct stat p, current, d;
    if (fstat(r->parentFD,&p) || lstat(r->parent,&current) ||
        !identical(&p,&current) || !S_ISDIR(current.st_mode)) return 0;
    return !fstatat(r->parentFD,r->folder,&d,AT_SYMLINK_NOFOLLOW) &&
           S_ISDIR(d.st_mode) && identical(&r->dir,&d);
}
void sm_end(void *token) {
    Review *r = token;
    if (!r) return;
    if (r->dirFD >= 0) close(r->dirFD);
    if (r->parentFD >= 0) close(r->parentFD);
    free(r->parent); free(r->folder); free(r->members); free(r->json); free(r);
}
void *sm_begin(const char *parent, const char *folder) {
    if (!parent || parent[0]!='/' || !leaf(folder) || strncmp(folder,"SiteMirror-",11)) return NULL;
    Review *r = calloc(1,sizeof(*r));
    if (!r) return NULL;
    r->parentFD = r->dirFD = -1;
    int fd = -1;
    r->parent = strdup(parent);
    r->folder = strdup(folder);
    if (!r->parent || !r->folder) goto fail;
    r->parentFD = open(parent,DIR_FLAGS);
    if (r->parentFD < 0) goto fail;
    r->dirFD = openat(r->parentFD,folder,DIR_FLAGS);
    if (r->dirFD < 0 || fstat(r->dirFD,&r->dir) || !attached(r)) goto fail;
    fd = openat(r->dirFD,MANIFEST,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
    if (fd < 0 || fstat(fd,&r->marker) || !S_ISREG(r->marker.st_mode) ||
        r->marker.st_nlink != 1 || r->marker.st_size <= 0 ||
        r->marker.st_size > 256LL*1024*1024) goto fail;
    r->size = (size_t)r->marker.st_size;
    r->json = malloc(r->size);
    if (!r->json) goto fail;
    for (size_t i=0; i<r->size;) {
        ssize_t n=read(fd,r->json+i,r->size-i);
        if (n < 0 && errno==EINTR) continue;
        if (n<=0) goto fail;
        i+=(size_t)n;
    }
    close(fd);
    if (!sm_allow(r,MANIFEST) || !sm_allow(r,".DS_Store") ||
        !sm_allow(r,"ARCHIVE-REPORT.txt")) { sm_end(r); return NULL; }
    return r;
fail:
    if (fd>=0) close(fd);
    sm_end(r); return NULL;
}
const void *sm_manifest(void *token) { return ((Review *)token)->json; }
size_t sm_manifest_size(void *token) { return ((Review *)token)->size; }
size_t sm_count(void *token) { return ((Review *)token)->count; }
int64_t sm_bytes(void *token) { return ((Review *)token)->total; }

int sm_allow(void *token, const char *name) {
    Review *r=token;
    if (!r || r->reviewed || !leaf(name)
        || strlen(name)>=sizeof(r->members[0].name) || r->length>=MAX_NAMES) return 0;
    if (r->capacity==r->length) {
        size_t capacity = r->capacity ? 2*r->capacity : 32;
        Member *next = realloc(r->members,capacity*sizeof(Member));
        if (!next) return 0;
        r->members=next; r->capacity=capacity;
    }
    Member *m=&r->members[r->length++];
    memset(m,0,sizeof(*m)); strcpy(m->name,name);
    return 1;
}

static int compare_name(const void *a,const void *b) {
    return strcmp(((const Member *)a)->name,((const Member *)b)->name);
}
static int scan(Review *r, int verifying) {
    if (!attached(r)) return 0;
    int fd=openat(r->dirFD,".",DIR_FLAGS);
    if (fd<0) return 0;
    DIR *stream=fdopendir(fd);
    if (!stream) {close(fd);return 0;}
    int ok=1, markerSeen=0;
    size_t count=0;
    int64_t total=0;
    for (;;) {
        errno=0;
        struct dirent *e=readdir(stream);
        if (!e) { if (errno) ok=0; break; }
        if (!strcmp(e->d_name,".") || !strcmp(e->d_name,"..")) continue;
        Member key={0};
        if (strlen(e->d_name)>=sizeof(key.name)) {ok=0;break;}
        strcpy(key.name,e->d_name);
        Member *m=bsearch(&key,r->members,r->length,sizeof(Member),compare_name);
        struct stat s;
        if (!m || fstatat(r->dirFD,key.name,&s,AT_SYMLINK_NOFOLLOW) ||
            !S_ISREG(s.st_mode) || s.st_nlink!=1 || s.st_size<0 ||
            s.st_size>INT64_MAX-total) {ok=0;break;}
        if (!strcmp(key.name,MANIFEST)) {
            if (!same_file(&r->marker,&s)) {ok=0;break;}
            markerSeen=1;
        }
        if (verifying) {
            if (!m->present || !same_file(&m->atReview,&s)) {ok=0;break;}
        } else {
            m->atReview=s; m->present=1;
        }
        count++; total+=s.st_size;
    }
    if (closedir(stream)) ok=0;
    if (!ok || !markerSeen) return 0;
    if (verifying) return count==r->count && total==r->total;
    r->count=count; r->total=total;
    return 1;
}
int sm_review(void *token) {
    Review *r=token;
    if (!r || r->reviewed) return 0;
    r->reviewed=-1;
    qsort(r->members,r->length,sizeof(Member),compare_name);
    for (size_t i=1;i<r->length;i++)
        if (!compare_name(&r->members[i-1],&r->members[i])) return 0;
    if (!scan(r,0)) return 0;
    free(r->json); r->json=NULL; r->size=0;
    r->reviewed=1;
    return 1;
}
int sm_unchanged(void *token) {
    Review *r=token;
    return r && r->reviewed==1 && !r->used && scan(r,1);
}
int sm_delete_confirmed(void *token) {
    Review *r=token;
    if (!sm_unchanged(r)) return 0;
    r->used=1;
    /* Remove the resume marker last, so a partial cleanup is retryable. */
    for (int last=0;last<=1;last++) {
        for (size_t i=0;i<r->length;i++) {
            Member *m=&r->members[i];
            if (!m->present || (!strcmp(m->name,MANIFEST))!=last) continue;
            struct stat s;
            if (!attached(r) || fstatat(r->dirFD,m->name,&s,AT_SYMLINK_NOFOLLOW) ||
                !same_file(&m->atReview,&s) || unlinkat(r->dirFD,m->name,0)) return 0;
        }
    }
    if (!attached(r) || unlinkat(r->parentFD,r->folder,AT_REMOVEDIR)) return 0;
    struct stat check;
    if (fstatat(r->parentFD,r->folder,&check,AT_SYMLINK_NOFOLLOW)!=-1 || errno!=ENOENT) return 0;
    struct stat p, current;
    return !fstat(r->parentFD,&p) && !lstat(r->parent,&current) && identical(&p,&current);
}
