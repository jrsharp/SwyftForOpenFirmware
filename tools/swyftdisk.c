/*
 * swyftdisk: read the text off a Swyft for Open Firmware disk, as RTF
 * or as plain text.
 *
 *     cc -o swyftdisk tools/swyftdisk.c
 *     swyftdisk /dev/rdisk2 > text.rtf        the floppy itself
 *     swyftdisk -t floppy.img > text.txt      an image of it, as plain text
 *     swyftdisk -d letter /dev/rdisk2         a file for each document:
 *                                             letter1.rtf, letter2.rtf ...
 *
 *     swyftdisk -b letter /dev/rdisk2         the same, as RTFD bundles, which is
 *                                             how TextEdit wants its pictures
 *
 *     swyftdisk -w /dev/rdisk2 a.rtf b.png    the other way: make the disk
 *                                             from RTF, RTFD, text, PNG or PBM,
 *                                             a document for each
 *
 * The disk is the one the editor's DISK command writes (src/port.fth):
 * the Cat's memory, from the start of its RAM, a track of 1400h bytes at
 * a time from the fourth track on, with an id block in sectors 0 and 1
 * that says where in it the text is.  The text is the Cat's own: a
 * character a byte, with bytes of C0h and up as accents, attributes and
 * paragraph formats (ref/cat240/B0SC240.TXT:  makepkt , ^fmt> ).
 *
 * Plain C, nothing but the standard library and open/read, so that it
 * builds on Mac OS X of any age and on anything else.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>

#define TRACK 0x1400L
#define RAM 0x400000L           /* addresses on the disk are the Cat's */
#define MAXDISK 819200L

static unsigned char *disk;
static long have;               /* bytes of the disk read so far */
static int fd;

static void die(const char *why)
{
    fprintf(stderr, "swyftdisk: %s\n", why);
    exit(1);
}

/* a raw floppy wants whole sectors, and is slow: read only what is needed */
static void need(long upto)
{
    long n;
    if (upto > MAXDISK) die("the id block points past the end of the disk");
    upto = (upto + TRACK - 1) / TRACK * TRACK;
    while (have < upto) {
        n = read(fd, disk + have, (size_t)TRACK);
        if (n < 0) { perror("swyftdisk: read"); exit(1); }
        if (n == 0) die("the disk is shorter than its id block says");
        have += n;
    }
}

static long be32(const unsigned char *p)
{
    return ((long)p[0] << 24) | ((long)p[1] << 16) | ((long)p[2] << 8) | p[3];
}

/* ------------------------------------------------------------ output */

static int rtf = 1;
static FILE *out;
static const char *prefix;      /* -d: a file for each document */
static int bundle;              /* -b: and that a directory, with pictures */
static char dir[1040];          /* its name */
static int docs;                /* how many have been started */
static int bold, uline;         /* what the output is in at the moment */
static int inpara;              /* something has been written in this one */

/* a paragraph's format, as the Cat kept it (lengths in half characters) */
struct fmt { int lsp, left, wide, indent, just; unsigned char tabs[20]; };
static struct fmt cur = { 1, 0x0e, 0x84, 0x0e, 0,
    { 0, 0x10, 0x02, 0x08, 0x20, 0x80, 0, 0x02 } };

#define HALF 72                 /* a half character at 10 to the inch, twips */
#define PAPER 12240             /* 8.5 inches */

static int pagedue;
static int opened;              /* the file being written has been begun */
static void file_start(void);
static void pic_flush(void);

static void attrs(int b, int u)
{
    if (!rtf) return;
    if (b != bold) fputs(b ? "\\b " : "\\b0 ", out);
    if (u != uline) fputs(u == 0 ? "\\ulnone " : u == 2 ? "\\uld " : "\\ul ",
                          out);
    bold = b; uline = u;
}

static void para_start(void)
{
    static const char *just[] = { "\\ql", "\\qr", "\\qc", "\\qj" };
    long right;
    int col;
    if (inpara) return;
    pic_flush();
    if (!opened) file_start();
    for (; pagedue; pagedue--) fputs(rtf ? "\\page\n" : "\f\n", out);
    inpara = 1;
    if (!rtf) return;
    right = PAPER - (long)(cur.left + cur.wide) * HALF;
    if (right < 0) right = 0;
    fprintf(out, "\\pard%s\\li%ld\\ri%ld\\fi%ld\\sl%d\\slmult1",
           just[cur.just & 3], (long)cur.left * HALF, right,
           (long)(cur.indent - cur.left) * HALF,
           cur.lsp == 3 ? 480 : cur.lsp == 2 ? 360 : 240);
    /* tab stops: a bit for each of 80 columns, and after those a bit
       for each that says the stop lines up decimal points */
    for (col = 0; col < 80; col++)
        if (cur.tabs[col >> 3] & (1 << (col & 7)))
            fprintf(out, "%s\\tx%ld",
                    cur.tabs[10 + (col >> 3)] & (1 << (col & 7))
                        ? "\\tqdec" : "", (long)col * 2 * HALF);
    putc(' ', out);
}

static void para_end(void)
{
    para_start();               /* an empty paragraph is still a line */
    attrs(0, 0);
    fputs(rtf ? "\\par\n" : "\n", out);
    inpara = 0;
}

static void page(void)
{
    pic_flush();
    if (inpara) para_end();
    pagedue++;                  /* written when something follows it */
}

static void file_start(void)
{
    char name[1100];
    opened = 1;
    if (prefix) {
        if (strlen(prefix) > 1000) die("that name is too long");
        sprintf(name, "%s%d.%s", prefix, ++docs,
                bundle ? "rtfd" : rtf ? "rtf" : "txt");
        if (bundle) {
            strcpy(dir, name);
            mkdir(dir, 0777);           /* it may be there already */
            strcat(name, "/TXT.rtf");
        }
        out = fopen(name, "w");
        if (!out) { perror(name); exit(1); }
    }
    if (rtf)
        fputs("{\\rtf1\\ansi\\deff0{\\fonttbl{\\f0\\fmodern Courier;}}\n"
              "\\paperw12240\\paperh15840\\margl0\\margr0"
              "\\margt1440\\margb1440\n\\f0\\fs24\n", out);
}

static void file_end(void)
{
    pic_flush();
    if (inpara) para_end();
    if (!opened) return;        /* a document with nothing in it */
    opened = 0;
    if (rtf) fputs("}\n", out);
    if (prefix && fclose(out) != 0) { perror("swyftdisk: write"); exit(1); }
}

/* a document break: the next file, or else a page break */
static void document(void)
{
    if (!prefix) { page(); return; }
    file_end();
    bold = uline = 0;
    pagedue = 0;
}

static void ch(int c, int b, int u)
{
    para_start();
    attrs(b, u);
    if (c == 0x09) { fputs(rtf ? "\\tab " : "\t", out); return; }
    if (c == 0x93) { fputs(rtf ? "\\~" : " ", out); return; }
    if (c < 0x20 || c > 0x7e) c = '?';     /* the Cat's own extra characters */
    if (rtf && (c == '\\' || c == '{' || c == '}')) putc('\\', out);
    putc(c, out);
}

/* ---------------------------------------------------------- pictures
 *
 * A picture is a run of lines, each the character BF, the byte E6, and a
 * piece of it, four bits to a byte (src/picture.fth says how).  The pieces
 * are put together here and written as a PNG, with its data not squeezed,
 * so that no library is needed.
 */

static int picw, pich;          /* bytes across, lines so far (0: none) */
static int picx, pics, picy;    /* where it begins, and its pixels' shape */
static unsigned char *pic;
static long picroom;
static int pics_done;           /* how many there have been: for names */
#define MAXBESIDE 16            /* the text on its lines, if it has any */
static const unsigned char *beside[MAXBESIDE], *besend[MAXBESIDE];
static int nbeside;
static void text(const unsigned char *p, const unsigned char *end, int *first);

static int nibs(const unsigned char *p)
{
    return ((p[0] & 15) << 4) | (p[1] & 15);
}

/* the piece at p, with n hidden bytes there: is it one? */
static int pic_piece(const unsigned char *p, long n)
{
    int rows, x, w, s, y;
    long i, need;
    if (n < 8) return 0;
    rows = p[1] & 15; x = nibs(p + 2); w = nibs(p + 4);
    s = p[6] & 15; y = p[7] & 15;
    if (rows < 1 || rows > 14 || w < 1 || x + w > 84 || !s || !y
        || n < 8 + 2L * rows * w) return 0;
    if (pich && ((p[0] & 1) || w != picw || x != picx || s != pics
                 || y != picy)) pic_flush();
    if (inpara) para_end();
    picw = w; picx = x; pics = s; picy = y;
    need = (long)(pich + rows) * w;
    if (need > picroom) {
        picroom = need + 100000;
        pic = (unsigned char *)realloc(pic, (size_t)picroom);
        if (!pic) die("no memory");
    }
    for (i = 0; i < (long)rows * w; i++)
        pic[(long)pich * w + i] = (unsigned char)nibs(p + 8 + 2 * i);
    pich += rows;
    return 1;
}

static FILE *png;               /* where its bytes go: 0, hex into out */
static int pngcol;
static unsigned long crc, ad_a, ad_b;

static void pbyte(int c)
{
    int k;
    c &= 255;
    if (png) putc(c, png);
    else {
        fprintf(out, "%02x", c);
        if (++pngcol % 36 == 0) putc('\n', out);
    }
    crc ^= (unsigned long)c;
    for (k = 0; k < 8; k++)
        crc = crc & 1 ? (crc >> 1) ^ 0xedb88320UL : crc >> 1;
}

static void p32(unsigned long v)
{
    pbyte((int)(v >> 24)); pbyte((int)(v >> 16));
    pbyte((int)(v >> 8));  pbyte((int)v);
}

static void chunk(const char *type, unsigned long n)
{
    p32(n);
    crc = 0xffffffffUL;
    while (*type) pbyte(*type++);
}

static void chunk_end(void) { p32((crc ^ 0xffffffffUL) & 0xffffffffUL); }

static void zbyte(int c)                /* one of the picture's own */
{
    pbyte(c);
    ad_a = (ad_a + (unsigned long)(c & 255)) % 65521UL;
    ad_b = (ad_b + ad_a) % 65521UL;
}

static void write_png(int w, int h)
{
    static const unsigned char sig[8] = { 137, 80, 78, 71, 13, 10, 26, 10 };
    int i, x, y;
    long line = w + 1L;                 /* each begins with a zero */
    pngcol = 0;
    for (i = 0; i < 8; i++) pbyte(sig[i]);
    chunk("IHDR", 13);
    p32((unsigned long)w * 8); p32((unsigned long)h);
    pbyte(1); pbyte(0); pbyte(0); pbyte(0); pbyte(0);   /* black and white */
    chunk_end();
    chunk("caTs", 2);                   /* ours: the shape of its pixels */
    pbyte(pics); pbyte(picy);
    chunk_end();
    chunk("IDAT", (unsigned long)(2 + h * (5 + line) + 4));
    pbyte(0x78); pbyte(0x01);
    ad_a = 1; ad_b = 0;
    for (y = 0; y < h; y++) {           /* a block for each line */
        pbyte(y == h - 1);
        pbyte((int)line); pbyte((int)(line >> 8));
        pbyte((int)~line); pbyte((int)(~line >> 8));
        zbyte(0);
        for (x = 0; x < w; x++) zbyte(~pic[(long)y * w + x] & 255);
    }
    p32((ad_b << 16) | ad_a);
    chunk_end();
    chunk("IEND", 0);
    chunk_end();
}

/* the picture gathered so far, as a paragraph of its own; or, when one of
   its lines has text after it, at the start of that text's paragraph */
static void pic_flush(void)
{
    char name[1100];
    int h = pich, nb = nbeside, i, some = 0;
    long wide, high;
    if (!h) return;
    pich = 0;
    nbeside = 0;
    if (nb)                     /* the blank lines that centre it go */
        for (; h > 1; h--) {
            for (i = 0; i < picw && !pic[i]; i++) ;
            if (i < picw) break;
            memmove(pic, pic + picw, (size_t)(h - 1) * (size_t)picw);
        }
    if (inpara) para_end();
    para_start();
    if (!rtf) {
        fprintf(out, "[picture, %d by %d]%s", picw * 8, h, nb ? " " : "");
        goto words;
    }
    /* eight pixels across are a character, 144 twips; and a pixel was
       shown scale/2 wide and yscale high */
    wide = picw * 144L;
    high = h * 18L * 2 * picy / pics;
    if (!nb) fprintf(out, "\\pard\\ql\\li%ld\\ri0\\fi0 ", picx * 144L);
    pics_done++;
    if (bundle) {
        sprintf(name, "%s/pic%d.png", dir, pics_done);
        png = fopen(name, "wb");
        if (!png) { perror(name); exit(1); }
        write_png(picw, h);
        if (fclose(png) != 0) { perror(name); exit(1); }
        png = 0;
        fprintf(out, "{{\\NeXTGraphic pic%d.png \\width%ld \\height%ld\n}",
                pics_done, wide, high);
        putc(0xac, out);
        putc('}', out);
    } else {
        fprintf(out, "{\\pict\\pngblip\\picw%d\\pich%d\\picwgoal%ld"
                "\\pichgoal%ld\n", picw * 8, h, wide, high);
        write_png(picw, h);
        putc('}', out);
    }
words:
    for (i = 0; i < nb; i++) {
        if (i) { para_end(); para_start(); }
        else while (beside[i] < besend[i] && *beside[i] == ' ') beside[i]++;
        text(beside[i], besend[i], &some);
    }
    para_end();
}

/* -------------------------------------------------------------- text */

static long odd;                /* characters that have no ASCII form */

/* a paragraph format: E2, then each byte as two bytes Fx Fy; two pairs
   in it are padding (see makepkt) */
static void packet(const unsigned char *p)
{
    int v[6], i, at = 1;
    for (i = 0; i < 6; i++) {
        v[i] = ((p[at] & 15) << 4) | (p[at + 1] & 15);
        at += (i == 0 || i == 5) ? 4 : 2;
    }
    cur.lsp = v[0]; cur.left = v[1]; cur.wide = v[2];
    cur.indent = v[3]; cur.just = v[5];
    for (i = 0; i < 20; i++)
        cur.tabs[i] = (unsigned char)(((p[17 + 2 * i] & 15) << 4)
                                      | (p[18 + 2 * i] & 15));
}

static void text(const unsigned char *p, const unsigned char *end, int *first)
{
    static int after;           /* a picture's line wants no return of its own */
    const unsigned char *q;
    int c, b, u;
    long skip, n;
    while (p < end) {
        c = *p++;
        if (c == 0xbf && p < end && *p == 0xe6) {       /* a picture's line */
            for (n = 1; n < end - p && p[n] >= 0xf0; n++) ;
            if (pic_piece(p + 1, n - 1)) {
                after = 1;
                p += n;
                *first = 0;
                for (q = p; q < end && *q != 0x0d && *q != 0x0c
                     && *q != 0x0b && *q != 0x0f; q++) ;
                if (q > p && nbeside < MAXBESIDE) {
                    beside[nbeside] = p;
                    besend[nbeside++] = q;
                    p = q;
                }
                continue;
            }
        }
        if (c < 0xc0) {
            b = u = 0;
            if (p < end && (*p & 0xf8) == 0xe8) {       /* its attributes */
                b = *p & 1;
                u = (*p & 4) ? 2 : (*p & 2) ? 1 : 0;
                p++;
            }
            if (p < end && *p >= 0xc0 && *p <= 0xcf) { p++; odd++; }
            if (c == 0x0d && after) ;
            else if (c == 0x0d) para_end();
            else if (c == 0x0c || c == 0x0f) page();
            else if (c == 0x0b) {       /* a document: 13 bytes of its own */
                if (!*first) document();
                while (p < end && *p >= 0xf0) p++;
            } else {
                if (c >= 0x80 && c != 0x93) odd++;
                ch(c, b, u);
            }
            after = 0;
            *first = 0;
        } else if (c == 0xe2 && end - p >= 0x38) {
            if (pich) pic_flush();      /* while the format is its own */
            packet(p - 1);
            p += 0x38;
        } else if (c == 0xe0 && end - p >= 3) {         /* hidden: skip it */
            skip = ((long)(signed char)p[0] << 16) | ((long)p[1] << 8) | p[2];
            p += 3;
            if (skip < 0 || skip > end - p) return;
            p += skip;
        }
        /* anything else from C0 up is data of the Cat's own: left out */
    }
}

/* ============================================================ writing
 *
 * The other way: RTF or plain text files into a disk the editor reads
 * (what  getforward  in ref/cat240/B1SC240.TXT expects to find).
 */

#define TEXT 0x420000L          /* where the Cat's text begins */
#define ENDTEXT 0x45fc20L       /* and where its room ends */
#define ROOM (ENDTEXT - TEXT - 0x400)

static unsigned char *img;      /* the text area, from TEXT */
static long len;                /* how much of it is written */
static long lost;               /* characters the Cat has no form for */

static const unsigned char docpkt[14] = {       /* a document, as new */
    0x0b, 0xf6, 0xfe, 0xf0, 0xfc, 0xf0, 0xfc, 0xfa,
    0xf0, 0xf0, 0xf1, 0xf0, 0xf0, 0xf2 };
static const struct fmt deffmt = { 1, 0x0e, 0x84, 0x0e, 0,
    { 0, 0x10, 0x02, 0x08, 0x20, 0x80, 0, 0x02 } };

static struct fmt wfmt;         /* the format the text is in so far */
static struct fmt want;         /* the format of the paragraph being read */
static int wstart = 1;          /* at the start of a paragraph */
static int held;                /* a picture: 1, read and waiting to be
                                   written; 2, with text going in beside it */
static void pic_plain(void);
static void pic_beside(void);
static void pic_rest(void);

static void put(int c)
{
    if (len >= ROOM) die("that is more text than the editor has room for");
    img[len++] = (unsigned char)c;
}

static void put_fmt(const struct fmt *f)        /* as makepkt */
{
    int v[6], i;
    v[0] = f->lsp; v[1] = f->left; v[2] = f->wide; v[3] = f->indent;
    v[4] = f->left + f->wide - f->indent; v[5] = f->just;
    put(0xe2);
    for (i = 0; i < 6; i++) {
        put(0xf0 | (v[i] >> 4)); put(0xf0 | (v[i] & 15));
        if (i == 0 || i == 5) { put(0xf0 | (v[i] & 15)); put(0xf0 | (v[i] & 15)); }
    }
    for (i = 0; i < 20; i++) {
        put(0xf0 | (f->tabs[i] >> 4)); put(0xf0 | (f->tabs[i] & 15));
    }
}

static void wchar(int c, int b, int u)
{
    if (held == 1) pic_beside();
    if (wstart && memcmp(&want, &wfmt, sizeof want) != 0) {
        put_fmt(&want);
        wfmt = want;
    }
    wstart = 0;
    if (c == '\t') c = 0x09;
    else if (c == 0xa0) c = 0x93;
    else if (c < 0x20 || c > 0x7e) { c = '?'; lost++; }
    put(c);
    if (b || u) put(0xe8 | (b ? 1 : 0) | (u == 2 ? 4 : u ? 2 : 0));
}

static void wbreak(int c)       /* a return, or a page break */
{
    int was = held;
    if (held == 1) pic_plain();
    else if (held == 2) pic_rest();
    wstart = 1;
    if (was && c == 0x0d) return;       /* it has ended its own line */
    put(c);
}

/* Windows' characters 80 to 9F, and Unicode's, that have a plain form */
static int plain(long u)
{
    switch (u) {
    case 0x91: case 0x92: case 0x2018: case 0x2019: return '\'';
    case 0x93: case 0x94: case 0x201c: case 0x201d: return '"';
    case 0x96: case 0x97: case 0x2013: case 0x2014: return '-';
    case 0x95: case 0x2022: return '*';
    case 0xa0: return 0xa0;
    case 0x09: return '\t';
    }
    return u >= 0x20 && u < 0x7f ? (int)u : 0x100;
}

/* lengths in an RTF file are in twips; the Cat's in half characters,
   and it keeps margins on whole ones */
static int halves(long twips, int lo, int hi)
{
    long h = (twips + HALF) / (2 * HALF) * 2;
    return (int)(h < lo ? lo : h > hi ? hi : h);
}


/* ---------------------------------------------------------- pictures
 *
 * The other way for these too: a PNG of any kind, or a PBM, to the Cat's
 * one bit to a pixel.  First unpacking a PNG's data (RFC 1951).
 */

struct bits { const unsigned char *p, *end; unsigned long hold; int n, bad; };

static int getbits(struct bits *b, int n)
{
    int v;
    while (b->n < n) {
        if (b->p >= b->end) { b->bad = 1; return 0; }
        b->hold |= (unsigned long)*b->p++ << b->n;
        b->n += 8;
    }
    v = (int)(b->hold & ((1UL << n) - 1));
    b->hold >>= n;
    b->n -= n;
    return v;
}

struct huff { short count[16], sym[288]; };

static void huff_make(struct huff *h, const unsigned char *lens, int n)
{
    int i;
    short at[16];
    memset(h->count, 0, sizeof h->count);
    for (i = 0; i < n; i++) h->count[lens[i]]++;
    h->count[0] = 0;
    at[1] = 0;
    for (i = 1; i < 15; i++) at[i + 1] = (short)(at[i] + h->count[i]);
    for (i = 0; i < n; i++)
        if (lens[i]) h->sym[at[lens[i]]++] = (short)i;
}

static int huff_get(struct bits *b, const struct huff *h)
{
    int k, code = 0, first = 0, at = 0;
    for (k = 1; k < 16; k++) {
        code |= getbits(b, 1);
        if (b->bad) return -1;
        if (code - first < h->count[k]) return h->sym[at + code - first];
        at += h->count[k];
        first = (first + h->count[k]) << 1;
        code <<= 1;
    }
    b->bad = 1;
    return -1;
}

/* unpack into o, room bytes; how many were got */
static long inflate(const unsigned char *p, const unsigned char *end,
                    unsigned char *o, long room)
{
    static const short lbase[] = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17,
        19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227,
        258 }, lext[] = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }, dbase[] = { 1, 2, 3, 4, 5,
        7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025,
        1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 }, dext[] = {
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9,
        10, 10, 11, 11, 12, 12, 13, 13 };
    static const unsigned char order[] = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5,
        11, 4, 12, 3, 13, 2, 14, 1, 15 };
    struct bits b;
    struct huff lit, dis;
    unsigned char lens[320];
    long at = 0, dist, n;
    int last, type, i, nl, nd, nc, s, r;

    b.p = p; b.end = end; b.hold = 0; b.n = 0; b.bad = 0;
    do {
        last = getbits(&b, 1);
        type = getbits(&b, 2);
        if (b.bad || type == 3) break;
        if (type == 0) {
            b.hold = 0; b.n = 0;
            if (b.end - b.p < 4) break;
            n = b.p[0] | (b.p[1] << 8);
            b.p += 4;
            if (n > b.end - b.p) n = b.end - b.p;
            if (n > room - at) n = room - at;
            memcpy(o + at, b.p, (size_t)n);
            at += n; b.p += n;
            continue;
        }
        memset(lens, 0, sizeof lens);
        if (type == 1) {
            memset(lens, 8, 144); memset(lens + 144, 9, 112);
            memset(lens + 256, 7, 24); memset(lens + 280, 8, 8);
            huff_make(&lit, lens, 288);
            memset(lens, 5, 30);
            huff_make(&dis, lens, 30);
        } else {
            nl = getbits(&b, 5) + 257;
            nd = getbits(&b, 5) + 1;
            nc = getbits(&b, 4) + 4;
            if (nl > 286 || nd > 30) break;
            for (i = 0; i < nc; i++) lens[order[i]] = (unsigned char)getbits(&b, 3);
            huff_make(&lit, lens, 19);
            memset(lens, 0, sizeof lens);
            for (i = 0; i < nl + nd && !b.bad; ) {
                s = huff_get(&b, &lit);
                if (s < 0) break;
                if (s < 16) { lens[i++] = (unsigned char)s; continue; }
                if (s == 16 && i == 0) { b.bad = 1; break; }
                nc = s == 16 ? lens[i - 1] : 0;
                r = s == 16 ? 3 + getbits(&b, 2) : s == 17
                    ? 3 + getbits(&b, 3) : 11 + getbits(&b, 7);
                while (r-- > 0 && i < nl + nd) lens[i++] = (unsigned char)nc;
            }
            huff_make(&lit, lens, nl);
            huff_make(&dis, lens + nl, nd);
        }
        for (;;) {
            s = huff_get(&b, &lit);
            if (b.bad || s == 256) break;
            if (s < 256) {
                if (at >= room) return at;
                o[at++] = (unsigned char)s;
                continue;
            }
            s -= 257;
            if (s > 28) { b.bad = 1; break; }
            n = lbase[s] + getbits(&b, lext[s]);
            s = huff_get(&b, &dis);
            if (s < 0 || s > 29) { b.bad = 1; break; }
            dist = dbase[s] + getbits(&b, dext[s]);
            if (dist > at) { b.bad = 1; break; }
            for (; n > 0 && at < room; n--, at++) o[at] = o[at - dist];
        }
    } while (!last && !b.bad && at < room);
    return at;
}

/* a picture read: a byte to a pixel, 0 black to 255 white */
static unsigned char *grey;
static long greyw, greyh;

static int grey_room(long w, long h)
{
    free(grey);
    grey = 0;
    if (w < 1 || h < 1 || w > 20000 || h > 20000 || w * h > 100000000L) return 0;
    grey = (unsigned char *)malloc((size_t)(w * h));
    if (!grey) die("no memory");
    memset(grey, 255, (size_t)(w * h));
    greyw = w; greyh = h;
    return 1;
}

static int paeth(int a, int b, int c)
{
    int pa = abs(b - c), pb = abs(a - c), pc = abs(a + b - 2 * c);
    return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
}

static int png_s, png_ys;       /* what a PNG of ours says of its pixels */

static int read_png(const unsigned char *p, long n)
{
    static const int x0[] = { 0, 4, 0, 2, 0, 1, 0 }, y0[] = { 0, 0, 4, 0, 2, 0, 1 },
        dx[] = { 8, 8, 4, 4, 2, 2, 1 }, dy[] = { 8, 8, 8, 4, 4, 2, 2 };
    static const int chans[] = { 1, 0, 3, 1, 2, 0, 4 };
    const unsigned char *pal = 0, *alpha = 0, *trns = 0;
    unsigned char *z, *raw, *row, *prev;
    long zn = 0, at, k, size, pw, ph, rb, x, y, bitat, v[4], sx;
    int depth, type, lace, ch, bpp, pass, f, a, i, npal = 0, nalpha = 0, g, op;

    if (n < 33 || memcmp(p, "\211PNG\r\n\032\n", 8) != 0) return 0;
    depth = p[24]; type = p[25]; lace = p[28];
    if (type > 6 || !chans[type] || lace > 1 || !depth || depth > 16
        || (depth & (depth - 1)) || (depth < 8 && type != 0 && type != 3)
        || !grey_room(be32(p + 16), be32(p + 20))) return 0;
    z = (unsigned char *)malloc((size_t)n);
    if (!z) die("no memory");
    for (at = 8; at + 12 <= n; at += k + 12) {
        k = be32(p + at);
        if (k < 0 || k > n - at - 12) break;
        if (memcmp(p + at + 4, "IDAT", 4) == 0)
            { memcpy(z + zn, p + at + 8, (size_t)k); zn += k; }
        else if (memcmp(p + at + 4, "caTs", 4) == 0 && k == 2)
            { png_s = p[at + 8] & 15; png_ys = p[at + 9] & 15; }
        else if (memcmp(p + at + 4, "PLTE", 4) == 0)
            { pal = p + at + 8; npal = (int)(k / 3); }
        else if (memcmp(p + at + 4, "tRNS", 4) == 0) {
            if (type == 3) { alpha = p + at + 8; nalpha = (int)k; }
            else if (k >= 2 * chans[type]) trns = p + at + 8;
        }
    }
    ch = chans[type];
    bpp = (ch * depth + 7) / 8;
    size = (greyh + 14) * (2 + (greyw * ch * depth + 7) / 8) * 2;
    raw = (unsigned char *)calloc(1, (size_t)size);
    prev = (unsigned char *)calloc(1, (size_t)(greyw * 8 + 8));
    if (!raw || !prev) die("no memory");
    k = zn > 2 ? inflate(z + 2, z + zn, raw, size) : 0;
    at = 0;
    for (pass = lace ? 0 : 6; pass < 7; pass++) {
        pw = lace ? (greyw - x0[pass] + dx[pass] - 1) / dx[pass] : greyw;
        ph = lace ? (greyh - y0[pass] + dy[pass] - 1) / dy[pass] : greyh;
        if (pw < 1 || ph < 1) continue;
        rb = (pw * ch * depth + 7) / 8;
        memset(prev, 0, (size_t)rb);
        for (y = 0; y < ph && at + 1 + rb <= k; y++, at += rb + 1) {
            f = raw[at];
            row = raw + at + 1;
            for (x = 0; x < rb; x++) {
                a = x >= bpp ? row[x - bpp] : 0;
                row[x] = (unsigned char)(row[x] + (f == 1 ? a : f == 2 ? prev[x]
                    : f == 3 ? (a + prev[x]) / 2 : f == 4
                    ? paeth(a, prev[x], x >= bpp ? prev[x - bpp] : 0) : 0));
            }
            memcpy(prev, row, (size_t)rb);
            for (x = 0; x < pw; x++) {
                op = 255;
                for (i = 0; i < ch; i++) {
                    bitat = (x * ch + i) * depth;
                    v[i] = depth == 16 ? (row[bitat / 8] << 8) | row[bitat / 8 + 1]
                        : (row[bitat / 8] >> (8 - depth - bitat % 8))
                          & ((1 << depth) - 1);
                }
                if (trns) {             /* one colour is clear */
                    for (i = 0; i < ch; i++)
                        if (v[i] != ((trns[2 * i] << 8) | trns[2 * i + 1])) break;
                    if (i == ch) op = 0;
                }
                if (type == 3) {
                    sx = v[0];
                    if (sx < nalpha) op = alpha[sx];
                    for (i = 0; i < 3; i++) v[i] = sx < npal ? pal[3 * sx + i] : 0;
                } else
                    for (i = 0; i < ch; i++)
                        v[i] = v[i] * 255 / ((1L << depth) - 1);
                if (type == 2 || type == 3 || type == 6)
                    g = (int)((v[0] * 299 + v[1] * 587 + v[2] * 114 + 500) / 1000);
                else g = (int)v[0];
                if (type == 4) op = (int)v[1];
                if (type == 6) op = (int)v[3];
                g = (g * op + 255 * (255 - op)) / 255;
                if (lace) grey[(y0[pass] + y * dy[pass]) * greyw
                               + x0[pass] + x * dx[pass]] = (unsigned char)g;
                else grey[y * greyw + x] = (unsigned char)g;
            }
        }
    }
    free(z); free(raw); free(prev);
    return k > 0;
}

static int read_pbm(const unsigned char *p, long n)
{
    const unsigned char *end = p + n;
    long v[2], x, y, rb;
    int i, kind;
    if (n < 8 || p[0] != 'P' || (p[1] != '1' && p[1] != '4')) return 0;
    kind = p[1];
    p += 2;
    for (i = 0; i < 2; i++) {
        while (p < end && (*p <= ' ' || *p == '#'))
            if (*p++ == '#') while (p < end && *p != '\n') p++;
        for (v[i] = 0; p < end && *p >= '0' && *p <= '9'; p++)
            if (v[i] < 100000) v[i] = v[i] * 10 + *p - '0';
    }
    if (!grey_room(v[0], v[1])) return 0;
    if (kind == '4') {
        p++;
        rb = (greyw + 7) / 8;
        for (y = 0; y < greyh && rb <= end - p; y++, p += rb)
            for (x = 0; x < greyw; x++)
                if (p[x >> 3] & (0x80 >> (x & 7))) grey[y * greyw + x] = 0;
    } else
        for (x = 0; p < end && x < greyw * greyh; p++)
            if (*p == '0' || *p == '1') grey[x++] = *p == '1' ? 0 : 255;
    return 1;
}

/* A picture waits here until it is known what comes after it.  Text in the
   same paragraph goes beside it, level with its middle: a picture's line
   is a line like any other, and may have text after its strip. */
static unsigned char *hink;
static long hbw, hh, hbx, htop;
static int hs, hys;

static long hlines(void) { return (htop + hh + 13) / 14; }

static void strip(long k)
{
    long n = htop + hh - 14 * k, r, x, y;
    int v;
    if (n > 14) n = 14;
    put(0xbf); put(0xe6);
    put(0xf0 | (k == 0)); put(0xf0 | (int)n);
    put(0xf0 | (int)(hbx >> 4)); put(0xf0 | (int)(hbx & 15));
    put(0xf0 | (int)(hbw >> 4)); put(0xf0 | (int)(hbw & 15));
    put(0xf0 | hs); put(0xf0 | hys);
    for (r = 0; r < n; r++)
        for (x = 0; x < hbw; x++) {
            y = 14 * k + r - htop;
            v = y < 0 ? 0 : hink[y * hbw + x];
            put(0xf0 | (v >> 4)); put(0xf0 | (v & 15));
        }
}

static void pic_plain(void)
{
    long k;
    for (k = 0; k < hlines(); k++) { strip(k); put(0x0d); }
    free(hink);
    held = 0;
}

static void pic_beside(void)
{
    long k, mid;
    if (memcmp(&want, &wfmt, sizeof want) != 0) {
        put_fmt(&want);
        wfmt = want;
    }
    htop = (hlines() * 14 - hh) / 2;
    /* inside the margin, which the screen has two characters in from its
       edge, and past the character that hides the strip */
    hbx = want.left / 2 + 3;
    if (hbx > 84 - hbw) hbx = 84 - hbw;
    mid = hlines() / 2;
    for (k = 0; k <= mid; k++) {
        strip(k);
        if (k < mid) put(0x0d);
    }
    for (k = 0; k < hbw; k++) put(' ');          /* the text clears it */
    held = 2;
    wstart = 0;
}

static void pic_rest(void)
{
    long k;
    put(0x0d);
    for (k = hlines() / 2 + 1; k < hlines(); k++) { strip(k); put(0x0d); }
    free(hink);
    held = 0;
}

/* Put the picture read into the text.  wide and high are the size it is
   to be, in twips (0: as it is); indent, how far in, or -1 to centre it.
   Its pixels are fitted to the 12" and 15" PowerBooks' screens, where a
   Cat's pixel is shown 1.5 wide and 2 high. */
#define SCALE 3
#define YSCALE 2
#define ACROSS 672

static void put_picture(long wide, long high, long indent)
{
    long w, h, x, y, i, k, sx0, sx1, sy0, sy1, sum, want_w;
    int s = SCALE, ys = YSCALE, plainbits = 1, bx, bw, v, t;
    unsigned char *ink;
    int *err, *cur_e, *next_e, *tmp;

    if (wide <= 0 || high <= 0) { wide = greyw * 18; high = greyh * 18; }
    for (i = 0; i < greyw * greyh && plainbits; i++)
        if (grey[i] != 0 && grey[i] != 255) plainbits = 0;

    /* one of our own, the size it was: every pixel as it was */
    w = h = 0;
    if (plainbits && png_s && png_ys && greyw % 8 == 0 && greyw <= ACROSS)
        { s = png_s; ys = png_ys; w = greyw; h = greyh; }
    else if (plainbits && greyw % 8 == 0 && greyw <= ACROSS
        && labs(wide - greyw * 18) * 50 <= wide)
        for (t = 1; t <= 6 && !w; t++)
            for (v = 2; v <= 8 && !w; v++)
                if (labs(high * v - greyh * 36 * t) * 100 <= high * v
                    && (high != greyh * 18 || 2 * t != v)) {
                    s = v; ys = t; w = greyw; h = greyh;
                }
    if (!w) {
        want_w = wide / 18;
        w = want_w > ACROSS ? ACROSS : want_w < 8 ? 8 : want_w;
        h = (long)((double)high / wide * w * s / (2 * ys) + 0.5);
        if (h < 1) h = 1;
    }
    bw = (int)((w + 7) / 8);
    ink = (unsigned char *)calloc((size_t)h, (size_t)bw);
    err = (int *)calloc((size_t)(2 * (w + 2)), sizeof *err);
    if (!ink || !err) die("no memory");
    cur_e = err + 1; next_e = err + w + 3;
    for (y = 0; y < h; y++) {
        sy0 = y * greyh / h; sy1 = (y + 1) * greyh / h;
        if (sy1 <= sy0) sy1 = sy0 + 1;
        for (x = 0; x < w; x++) {
            sx0 = x * greyw / w; sx1 = (x + 1) * greyw / w;
            if (sx1 <= sx0) sx1 = sx0 + 1;
            sum = 0;
            for (i = sy0; i < sy1; i++)
                for (k = sx0; k < sx1; k++) sum += grey[i * greyw + k];
            v = (int)(sum / ((sy1 - sy0) * (sx1 - sx0))) + cur_e[x] / 16;
            t = v < 128 ? 0 : 255;      /* Floyd and Steinberg's way */
            if (!t) ink[y * bw + (x >> 3)] |= (unsigned char)(0x80 >> (x & 7));
            v -= t;
            cur_e[x + 1] += v * 7; next_e[x - 1] += v * 3;
            next_e[x] += v * 5; next_e[x + 1] += v;
        }
        tmp = cur_e; cur_e = next_e; next_e = tmp;
        memset(next_e - 1, 0, (size_t)(w + 2) * sizeof *err);
    }
    bx = indent < 0 ? (84 - bw) / 2 : (int)((indent + 72) / 144);
    if (bx > 84 - bw) bx = 84 - bw;

    if (held || !wstart) wbreak(0x0d);
    free(err);
    hink = ink; hbw = bw; hh = h; hbx = bx; htop = 0; hs = s; hys = ys;
    held = 1;
}

static long unread;             /* pictures of a kind not known here */

static void put_image(const unsigned char *p, long n, long wide, long high,
                      long indent)
{
    png_s = png_ys = 0;
    if (read_png(p, n) || read_pbm(p, n)) put_picture(wide, high, indent);
    else unread++;
}

static unsigned char *slurp(const char *name, long *n)
{
    unsigned char *b = 0;
    long room = 0;
    size_t k;
    FILE *f = fopen(name, "rb");
    *n = 0;
    if (!f) return 0;
    do {
        room += 1000000;
        b = (unsigned char *)realloc(b, (size_t)room);
        if (!b) die("no memory");
        k = fread(b + *n, 1, (size_t)(room - *n), f);
        *n += (long)k;
    } while (*n == room);
    if (ferror(f)) { free(b); b = 0; }
    fclose(f);
    return b;
}

/* a control word's number */
static const unsigned char *number(const unsigned char *p,
                                   const unsigned char *end, long *v)
{
    int neg = p < end && *p == '-';
    if (neg) p++;
    for (*v = 0; p < end && *p >= '0' && *p <= '9'; p++)
        if (*v < 100000000L) *v = *v * 10 + *p - '0';
    if (neg) *v = -*v;
    return p;
}

/* what is in a group after \pict : up to the brace that ends it */
static const unsigned char *read_pict(const unsigned char *p,
                                      const unsigned char *end, long indent)
{
    long wide = 0, high = 0, sx = 100, sy = 100, v, n = 0;
    int depth = 0, k, half = 0, hi = 0, d;
    char w[32];
    unsigned char *data = (unsigned char *)malloc((size_t)(end - p) + 1);
    if (!data) die("no memory");
    while (p < end) {
        if (*p == '{') { depth++; p++; continue; }
        if (*p == '}') { if (depth-- == 0) break; p++; continue; }
        if (*p == '\\') {
            p++;
            for (k = 0; p < end && (*p | 32) >= 'a' && (*p | 32) <= 'z'; p++)
                if (k < 31) w[k++] = (char)*p;
            w[k] = 0;
            if (!k) { if (p < end) p++; continue; }
            p = number(p, end, &v);
            if (p < end && *p == ' ') p++;
            if (strcmp(w, "bin") == 0 && v > 0) {
                if (v > end - p) v = end - p;
                if (!depth) { memcpy(data + n, p, (size_t)v); n += v; }
                p += v;
            }
            else if (depth) ;
            else if (strcmp(w, "picwgoal") == 0) wide = v;
            else if (strcmp(w, "pichgoal") == 0) high = v;
            else if (strcmp(w, "picscalex") == 0) sx = v;
            else if (strcmp(w, "picscaley") == 0) sy = v;
            continue;
        }
        d = *p >= '0' && *p <= '9' ? *p - '0'
            : (*p | 32) >= 'a' && (*p | 32) <= 'f' ? (*p | 32) - 'a' + 10 : -1;
        p++;
        if (d < 0 || depth) continue;
        if (half) data[n++] = (unsigned char)(hi << 4 | d);
        else hi = d;
        half = !half;
    }
    if (n) put_image(data, n, wide * sx / 100, high * sy / 100, indent);
    free(data);
    return p;
}

static const char *indir;       /* the RTFD being read */

/* after \NeXTGraphic : a file's name, and its size; to the brace */
static const unsigned char *read_graphic(const unsigned char *p,
                                         const unsigned char *end, long indent)
{
    char name[1400];
    size_t k;
    long wide = 0, high = 0, n;
    unsigned char *data;
    name[0] = 0;
    if (indir && strlen(indir) < 1000) sprintf(name, "%s/", indir);
    k = strlen(name);
    while (p < end && *p == ' ') p++;
    for (; p < end && *p != '\\' && *p != '}'; p++)
        if (k < sizeof name - 1 && *p != '\n' && *p != '\r') name[k++] = (char)*p;
    while (k && name[k - 1] == ' ') k--;
    name[k] = 0;
    for (; p < end && *p != '}'; p++) {
        if (end - p > 7 && memcmp(p, "\\width", 6) == 0)
            p = number(p + 6, end, &wide) - 1;
        else if (end - p > 8 && memcmp(p, "\\height", 7) == 0)
            p = number(p + 7, end, &high) - 1;
    }
    data = indir && !strchr(name + strlen(indir) + 1, '/') ? slurp(name, &n) : 0;
    if (data) put_image(data, n, wide, high, indent);
    else unread++;
    free(data);
    return p;
}

struct rstate { int b, u, skip; };

static void read_rtf(const unsigned char *p, const unsigned char *end)
{
    struct rstate st[100], cs;
    int depth = 0, uc = 1, dec = 0, tabbed = 0, n, neg, c, have, i;
    int mark = 0;               /* the character that stands for a picture */
    long paperw = 12240, margl = 1800, margr = 1800;
    long li = 0, ri = 0, fi = 0, sl = 0, v, edge;
    char w[32];

    cs.b = cs.u = cs.skip = 0;
    want = deffmt;
    while (p < end) {
        c = *p++;
        if (c == '{') { if (depth < 100) st[depth] = cs; depth++; continue; }
        if (c == '}') {
            if (depth > 0) depth--;
            if (depth < 100) cs = st[depth];
            continue;
        }
        if (c == '\r' || c == '\n') continue;
        if (c != '\\' && c == 0xac && mark) { mark = 0; continue; }
        if (c != '\\') { if (!cs.skip) wchar(plain(c), cs.b, cs.u); continue; }
        if (p >= end) break;
        c = *p++;
        if (c == '\\' || c == '{' || c == '}') {
            if (!cs.skip) wchar(c, cs.b, cs.u);
            continue;
        }
        if (c == '*') { cs.skip = 1; continue; }
        if (c == '~') { if (!cs.skip) wchar(0xa0, cs.b, cs.u); continue; }
        if (c == '-' || c == '_') {
            if (c == '_' && !cs.skip) wchar('-', cs.b, cs.u);
            continue;
        }
        if (c == '\'') {
            v = 0;
            for (i = 0; i < 2 && p < end; i++, p++)
                v = v * 16 + (*p <= '9' ? *p - '0' : (*p | 32) - 'a' + 10);
            if (v == 0xac && mark) { mark = 0; continue; }
            if (!cs.skip) wchar(plain(v), cs.b, cs.u);
            continue;
        }
        n = 0; neg = 0; v = 0; have = 0;
        if (c == '\r' || c == '\n') strcpy(w, "par");  /* \ at a line's end */
        else {
            if ((c | 32) < 'a' || (c | 32) > 'z') continue;
            for (p--; p < end && (*p | 32) >= 'a' && (*p | 32) <= 'z'; p++)
                if (n < 31) w[n++] = (char)*p;
            w[n] = 0;
            if (p < end && *p == '-') { neg = 1; p++; }
            for (; p < end && *p >= '0' && *p <= '9'; p++, have = 1)
                v = v * 10 + (*p - '0');
            if (neg) v = -v;
            if (p < end && *p == ' ') p++;
        }
#define W(x) (strcmp(w, x) == 0)
        edge = want.just == 2 ? -1 : margl + li;        /* for a picture */
        if (W("shppict")) cs.skip = 0;          /* Word's, after its \* */
        if (W("pict") && !cs.skip) { p = read_pict(p, end, edge); continue; }
        if (W("NeXTGraphic") && !cs.skip) {
            p = read_graphic(p, end, edge);
            mark = 1;
            continue;
        }
        if (W("fonttbl") || W("colortbl") || W("stylesheet") || W("info")
            || W("pict") || W("nonshppict") || W("header") || W("footer") || W("footnote")
            || W("headerl") || W("headerr") || W("footerl") || W("footerr")
            || W("object") || W("fldinst") || W("listtable")
            || W("listoverridetable") || W("expandedcolortbl"))
            cs.skip = 1;
        else if (W("uc")) uc = (int)v;
        else if (W("paperw")) paperw = v;
        else if (W("margl")) margl = v;
        else if (W("margr")) margr = v;
        if (cs.skip) continue;
        if (W("u")) {
            if (v < 0) v += 65536L;
            wchar(plain(v), cs.b, cs.u);
            for (i = 0; i < uc && p < end; i++) {       /* its stand-in */
                if (*p == '\\' && p + 1 < end && p[1] == '\'') p += 4;
                else if (*p != '{' && *p != '}' && *p != '\\') p++;
            }
            if (p > end) p = end;
        }
        else if (W("par") || W("line") || W("sect")) {
            if (!held && wstart
                && memcmp(&want, &wfmt, sizeof want) != 0) {
                put_fmt(&want);                 /* an empty one has it too */
                wfmt = want;
            }
            wbreak(0x0d);
        }
        else if (W("page")) wbreak(0x0c);
        else if (W("tab")) wchar('\t', cs.b, cs.u);
        else if (W("b")) cs.b = !have || v;
        else if (W("ul")) cs.u = (!have || v) ? 1 : 0;
        else if (W("uld") || W("uldash") || W("uldashd")) cs.u = 2;
        else if (W("ulnone")) cs.u = 0;
        else if (W("plain")) cs.b = cs.u = 0;
        else if (W("lquote") || W("rquote")) wchar('\'', cs.b, cs.u);
        else if (W("ldblquote") || W("rdblquote")) wchar('"', cs.b, cs.u);
        else if (W("emdash") || W("endash")) wchar('-', cs.b, cs.u);
        else if (W("bullet")) wchar('*', cs.b, cs.u);
        else if (W("pard")) {
            li = ri = fi = sl = 0; tabbed = 0; dec = 0;
            want.just = 0; memcpy(want.tabs, deffmt.tabs, 20);
        }
        else if (W("ql")) want.just = 0;
        else if (W("qr")) want.just = 1;
        else if (W("qc")) want.just = 2;
        else if (W("qj")) want.just = 3;
        else if (W("li")) li = v;
        else if (W("ri")) ri = v;
        else if (W("fi")) fi = v;
        else if (W("sl")) sl = v < 0 ? -v : v;
        else if (W("tqdec")) dec = 1;
        else if (W("tx")) {
            if (!tabbed) { memset(want.tabs, 0, 20); tabbed = 1; }
            v = (margl + v + HALF) / (2 * HALF);
            if (v >= 0 && v < 80) {
                want.tabs[v >> 3] |= (unsigned char)(1 << (v & 7));
                if (dec) want.tabs[10 + (v >> 3)] |= (unsigned char)(1 << (v & 7));
            }
            dec = 0;
        }
        else continue;
        /* the Cat's margins are from the edge of the paper */
        want.left = halves(margl + li, 6, 120);
        edge = halves(paperw - margr - ri, 0, 160);
        if (edge < want.left + 20) edge = want.left + 20;
        want.wide = (int)edge - want.left;
        want.indent = halves(margl + li + fi, 6, (int)edge - 20);
        want.lsp = sl > 420 ? 3 : sl > 300 ? 2 : 1;
    }
}

static void read_plain(const unsigned char *p, const unsigned char *end)
{
    want = deffmt;
    for (; p < end; p++) {
        if (*p == '\r' && p + 1 < end && p[1] == '\n') continue;
        if (*p == '\n' || *p == '\r') wbreak(0x0d);
        else if (*p == '\f') wbreak(0x0c);
        else wchar(*p, 0, 0);
    }
}

static void wr32(unsigned char *p, long v)
{
    p[0] = (unsigned char)(v >> 24); p[1] = (unsigned char)(v >> 16);
    p[2] = (unsigned char)(v >> 8);  p[3] = (unsigned char)v;
}

static int uniform(const unsigned char *p, long n)
{
    long i;
    for (i = 1; i < n; i++) if (p[i] != p[0]) return 0;
    return 1;
}

static void write_all(int f, const unsigned char *p, long n)
{
    long k;
    while (n > 0) {
        k = write(f, p, (size_t)(n > TRACK ? TRACK : n));
        if (k <= 0) { perror("swyftdisk: write"); exit(1); }
        p += k; n -= k;
    }
}

static int write_disk(const char *disk_name, int force, int nfiles, char **files)
{
    unsigned char *trk, *buf;
    char name[1100];
    struct stat sb;
    long n, gap, first, last, total;
    int i, f;
    unsigned long id_n;

    img = (unsigned char *)calloc(1, (size_t)(ENDTEXT - TEXT + 2 * TRACK));
    trk = (unsigned char *)calloc(1, (size_t)TRACK);
    if (!img || !trk) die("no memory");

    memset(img, 0x0d, 8);  len = 8;
    wfmt = deffmt;
    for (i = 0; i < nfiles; i++) {
        indir = 0;
        if (strlen(files[i]) > 1000) die("that name is too long");
        strcpy(name, files[i]);
        if (stat(name, &sb) == 0 && S_ISDIR(sb.st_mode)) {
            strcat(name, "/TXT.rtf");   /* an RTFD */
            indir = files[i];
        }
        buf = slurp(name, &n);
        if (!buf) { perror(name); return 1; }
        memcpy(img + len, docpkt, 14);  len += 14;      /* a document each */
        wstart = 1;
        if (i) wfmt.lsp = -1;           /* say its format, whatever it is */
        if (n >= 5 && memcmp(buf, "{\\rtf", 5) == 0) read_rtf(buf, buf + n);
        else if ((n > 8 && memcmp(buf, "\211PNG", 4) == 0)
                 || (n > 8 && buf[0] == 'P' && (buf[1] == '1' || buf[1] == '4')
                     && buf[2] <= ' ' && buf[3] <= '9')) {
            want = wfmt = deffmt;
            put_image(buf, n, 0L, 0L, -1L);
        }
        else read_plain(buf, buf + n);
        free(buf);
        if (held || !wstart) wbreak(0x0d);      /* every one ends with a return */
    }
    if (len == 8 + 14L * nfiles) die("there is no text in that");
    if (img[len - 1] != 0x0d) wbreak(0x0d);     /* the cursor's place */
    gap = len;
    memcpy(img + len, docpkt, 14);  len += 14;  /* the end of the text */
    memset(img + len, 0x0d, 0x20);  len += 0x20;

    trk[0x66] = 0x33; trk[0x67] = 0x26;
    total = TEXT + len - RAM;
    trk[0x68] = (unsigned char)(((total + TRACK - 1) / TRACK) >> 8);
    trk[0x69] = (unsigned char)((total + TRACK - 1) / TRACK);
    memcpy(trk + 0x80, "SWOF", 4);
    wr32(trk + 0x84, TEXT);             wr32(trk + 0x8c, TEXT + len);
    wr32(trk + 0xc4, TEXT + 8);         wr32(trk + 0xc8, ENDTEXT - 0x20);
    wr32(trk + 0xcc, TEXT + gap);       wr32(trk + 0xd0, ENDTEXT - 0x2e);
    wr32(trk + 0xd4, ENDTEXT - 0x2e);   wr32(trk + 0xd8, TEXT + gap - 1);
    wr32(trk + 0xe4, TEXT + gap);       wr32(trk + 0xe8, TEXT);
    wr32(trk + 0xec, ENDTEXT);          wr32(trk + 0xf0, TEXT);
    /* a number of its own, by which the editor tells this disk from others
       (SOURCE_DATE_EPOCH in place of the time makes the same disk twice) */
    id_n = getenv("SOURCE_DATE_EPOCH")
        ? (unsigned long)atol(getenv("SOURCE_DATE_EPOCH"))
        : (unsigned long)time((time_t *)0);
    for (i = 0; i < len; i++)
        id_n = (id_n * 31 + img[i]) & 0xffffffffUL;
    wr32(trk + 0x100, id_n | 1);
    memcpy(trk + 0x200, trk, 0x200);    /* the id block is there twice */

    /* as the editor does: never over a disk that holds something */
    buf = (unsigned char *)malloc((size_t)TRACK);
    if (!buf) die("no memory");
    f = open(disk_name, O_RDWR);
    if (f >= 0 && !force) {
        n = read(f, buf, (size_t)TRACK);
        if (n < 0) { perror(disk_name); return 1; }
        if (n > 0x400 && buf[0x266] == 0x33 && buf[0x267] == 0x26)
            die("that disk has a text of the editor's on it; -f writes "
                "over it");
        if (n > 0 && !uniform(buf, n))
            die("that disk is not blank; -f writes over it");
    }
    if (f < 0) f = open(disk_name, O_RDWR | O_CREAT, 0666);
    if (f < 0) { perror(disk_name); return 1; }
    if (lseek(f, 0L, SEEK_SET) != 0) { perror(disk_name); return 1; }
    write_all(f, trk, TRACK);

    /* the text sits where the Cat's memory would, three tracks in */
    first = (TEXT - RAM) / TRACK;
    last = (total - 1) / TRACK;
    if (lseek(f, (first + 3) * TRACK, SEEK_SET) < 0) { perror(disk_name); return 1; }
    /* img begins at TEXT, which is part of the way into its track */
    n = (TEXT - RAM) % TRACK;
    memmove(img + n, img, (size_t)len);
    memset(img, 0, (size_t)n);
    write_all(f, img, (last - first + 1) * TRACK);
    if (close(f) != 0) { perror(disk_name); return 1; }

    fprintf(stderr, "swyftdisk: %d document%s, %ld bytes of text\n",
            nfiles, nfiles == 1 ? "" : "s", gap - 8);
    if (lost)
        fprintf(stderr, "swyftdisk: %ld characters the editor has no form "
                "for were written as ?\n", lost);
    if (unread)
        fprintf(stderr, "swyftdisk: %ld picture%s left out: only PNG and "
                "PBM can be read\n", unread, unread == 1 ? " was" : "s were");
    return 0;
}

int main(int argc, char **argv)
{
    const unsigned char *id;
    long bot, eot, gap, bou, beot, dbou, shift, off, top;
    int first = 1, a = 1, wr = 0, force = 0;

    out = stdout;
    for (; a < argc && argv[a][0] == '-'; a++) {
        if (strcmp(argv[a], "-t") == 0) rtf = 0;
        else if (strcmp(argv[a], "-d") == 0 && a + 1 < argc) prefix = argv[++a];
        else if (strcmp(argv[a], "-b") == 0 && a + 1 < argc)
            { prefix = argv[++a]; bundle = 1; }
        else if (strcmp(argv[a], "-w") == 0) wr = 1;
        else if (strcmp(argv[a], "-f") == 0) force = 1;
        else break;
    }
    if (bundle) rtf = 1;
    if (wr && argc - a >= 2 && argv[a][0] != '-')
        return write_disk(argv[a], force, argc - a - 1, argv + a + 1);
    if (wr || argc - a != 1 || argv[a][0] == '-') {
        fprintf(stderr, "usage: swyftdisk [-t] [-d NAME | -b NAME] DISK > FILE\n"
            "       swyftdisk -w [-f] DISK FILE...\n"
            "  DISK     a Swyft for Open Firmware disk (/dev/rdisk2, say),\n"
            "           or an image of one\n"
            "  -t       write plain text, not RTF\n"
            "  -d NAME  write each document to a file of its own:\n"
            "           NAME1.rtf, NAME2.rtf ... (.txt with -t)\n"
            "  -b NAME  the same, as NAME1.rtfd ..., for TextEdit: it does not\n"
            "           show the pictures in an RTF file, only in an RTFD\n"
            "  -w       make the disk: each FILE (RTF, RTFD, plain text,\n"
            "           or a PNG or PBM picture) becomes a document on it\n"
            "  -f       even if the disk has something on it\n");
        return 2;
    }
    fd = open(argv[a], O_RDONLY);
    if (fd < 0) { perror(argv[a]); return 1; }
    disk = (unsigned char *)malloc((size_t)MAXDISK);
    if (!disk) die("no memory");

    need(TRACK);
    id = disk + 0x200;
    if (id[0x66] != 0x33 || id[0x67] != 0x26) id = disk;    /* the copy */
    if (id[0x66] != 0x33 || id[0x67] != 0x26)
        die("this is not one of the editor's disks");

    bot = be32(id + 0xc4);  eot = be32(id + 0xc8);  gap = be32(id + 0xcc);
    bou = be32(id + 0xd0);  beot = be32(id + 0xd4); dbou = be32(id + 0xe4);
    /* the free space between the two halves of the text is not on the
       disk: what was above it in memory is lower by its size */
    shift = bou - dbou;
    off = 3 * TRACK - RAM;      /* from an address to a place on the disk */
    if (bot < RAM || gap < bot || beot < gap || eot < beot || shift < 0
        || beot - shift < gap)
        die("the id block makes no sense");
    top = eot - shift + off;
    if (top < 0) die("the id block makes no sense");
    need(top);

    text(disk + bot + off, disk + gap + off, &first);
    text(disk + beot - shift + off, disk + eot - shift + off, &first);
    if (!prefix && !opened) file_start();
    file_end();
    if (prefix)
        fprintf(stderr, "swyftdisk: %d document%s\n", docs,
                docs == 1 ? "" : "s");

    if (odd)
        fprintf(stderr, "swyftdisk: %ld accented or special characters "
                "are shown as ? or without their accent\n", odd);
    return 0;
}
