// SiteMirror 3.3. URLs are resolved by WebKit. Disk names are archive-relative.
function archive(input) {
    const {source,url,root,kind,depth,depthLimit,pageLimit,known,cdns} = input;
    const origin = new URL(root).origin;
    const current = input.current || 'index.html';
    const directory = p=>p.includes('/') ? p.split('/')[0] : '';
    const relative = p=>directory(current)===directory(p) ? p.split('/').pop() :
        (directory(current) ? '../' : '')+p;
    const localToken = /(^|["'(\s,])((?:\.\.\/)?(?:Pages\/|Assets\/)?(?:[pa]\d+-[a-z0-9_-]{1,36}\.[a-z0-9]{1,12}|index\.html))(?=$|["')\s,#])/gi;
    if(kind==='relink') {
        // Patch only local attributes and CSS, never visible page text.
        const aliases = new Map(input.aliases);
        function rewrite(t) {
            return t.replace(localToken,(whole,lead,path)=>{
                const key = new URL(path,'https://offline.invalid/'+current).pathname.slice(1);
                return aliases.has(key) ? lead+relative(aliases.get(key)) : whole;
            });
        }
        if(input.css) return rewrite(source);
        const d=document.implementation.createHTMLDocument('');
        const shell=source.match(/^(?:<!doctype html>\s*)?<html\b[^>]*>/i);
        d.documentElement.innerHTML=source.replace(/^<!doctype html>\s*<html\b[^>]*>/i,'').replace(/<\/html>\s*$/i,'');
        for(const n of d.querySelectorAll('*')) {
            for (const a of ['href','src','srcset','style','poster','background','xlink:href']) {
                if(n.hasAttribute(a)) n.setAttribute(a,rewrite(n.getAttribute(a)));
            }
            if(n.localName==='style') n.textContent=rewrite(n.textContent);
        }
        const opening=(shell?shell[0]:'<!doctype html><html>').replace(/style="([^"]*)"/gi,(_,v)=>'style="'+rewrite(v.replace(/&quot;/g,'"')).replace(/"/g,'&quot;')+'"');
        return opening+d.documentElement.innerHTML+'</html>';
    }
    function keyFor(u) {
        u.hash='';
        return u.href.replace(/%[0-9a-fA-F]{2}/g,code=>{
            const ch=String.fromCharCode(parseInt(code.slice(1),16));
            return /^[a-zA-Z0-9_~-]$/.test(ch)?ch:code.toUpperCase();
        });
    }
    const offset=input.offset||0;
    if(!offset) globalThis.smQueue={seen:new Map(),pages:0,length:0};
    const cache=globalThis.smQueue;
    if(!cache || cache.length!==offset) return {reload:true};
    for (const e of known) {
        cache.seen.set(keyFor(new URL(e.url)),e.file);
        if(e.page)cache.pages++;
        cache.length++;
    }
    const added=[],pending=new Map();
    let pages=cache.pages, skipped=0, repeated=0,base=url;
    const assetExt=/^(?:css|js|mjs|cjs|wasm|map|woff2?|ttf|otf|eot|pdf|jpe?g|gif|avif|webp|png|svgz?|ico|bmp|tiff?|heic|jxl|mp3|wav|webm|mp4|m4a|m4v|mov|mpeg|flac|aac|opus|ogg|ogv|vtt|srt|json|txt|xml|docx?|xlsx?|pptx?|rtf|odt|ods|odp|csv|tsv|epub|zip|rar|7z|gz|tgz|bz2|tar|xz|webmanifest|ics|vcf|bin)$/i;
    function reference(raw,page=false,hint='bin') {
        const s=(raw||'').trim();
        if(!s)return '';
        if(s.startsWith('#')||(!page && /^data:(?:image|font|audio|video)\//i.test(s)))return s;
        let u;
        try {u=new URL(s,base);} catch {skipped++;return '';}
        if(!/^https?:$/.test(u.protocol)||u.username||u.password||u.href.length>8192) {skipped++;return '';}
        const ext=(u.pathname.match(/\.([a-z0-9]+)$/i)||['',''])[1].toLowerCase();
        if(page&&assetExt.test(ext))page=false;
        if(u.origin!==origin&&(page||u.protocol!=='https:'||u.port||!cdns.includes(u.hostname))) {
            skipped++;return page?u.href:'';
        }
        let route=u.pathname+u.search;
        try {route=decodeURIComponent(route)} catch {}
        if(/(?:^|[/?&=_-])(?:log[-_]?out|sign[-_]?out|delete|remove|unsubscribe|destroy|checkout|cancel|revoke)(?:$|[./?&=_-])/i.test(route)) {
            skipped++;return '';
        }
        const fragment=u.hash;
        const key=keyFor(u);
        const found=cache.seen.get(key)||pending.get(key);
        if(found) {repeated++;return relative(found)+fragment;}
        if(page&&((depthLimit>=0&&depth>=depthLimit)||(pageLimit>0&&pages>=pageLimit))) {
            skipped++; return u.href+fragment;
        }
        const suffix=page?'html':(hint==='css'?'css':assetExt.test(ext)?ext:hint);
        let slug=u.pathname.split('/').filter(Boolean).pop()||'home';
        slug=slug.replace(/\.[a-z0-9]{1,12}$/i,'').toLowerCase().replace(/[^a-z0-9_-]+/g,'-').replace(/^-+|-+$/g,'').slice(0,36)||(page?'page':'file');
        const file=(page?'Pages/p':'Assets/a')+(cache.length+added.length)+'-'+slug+'.'+suffix;
        added.push({url:u.href,file,page,depth:page?depth+1:depth});
        pending.set(key,file); if(page)pages++;
        return relative(file)+fragment;
    }
    const result=text=>({text,added,skipped,repeated});
    if(kind==='xml') {
        const doc=new DOMParser().parseFromString(source,'application/xml');
        const name=doc.documentElement.localName;
        if(name==='urlset'||name==='sitemapindex') {
            for(const loc of doc.getElementsByTagNameNS('*','loc')) {
                const parent=loc.parentNode.localName;
                if(parent==='url'||parent==='sitemap') reference(loc.textContent,parent==='url','xml');
                else if(['image','video'].includes(parent)) reference(loc.textContent);
            }
        }
        return result(source);
    }
    function discoverModules(source) {
        // Keep script files inactive. Only follow literal module and import.meta asset paths.
        const imports=/(?:\b(?:import|export)\s+(?:[^;"'\n]*?\sfrom\s*)?|\bimport\s*\(\s*|\bnew\s+URL\(\s*)["']((?:\.{1,2}\/|\/|https:\/\/)[^"'\n]+)["']/g;
        for (const m of source.matchAll(imports)) reference(m[1],false,m[0].startsWith('new')?'bin':'js');
    }
    if(kind==='js') { discoverModules(source); return result(source); }
    function css(text) {
        // Skip comments and standalone strings. Preserve media conditions after imports.
        const token = /\/\*[\s\S]*?\*\/|(@import\s+)(?:"((?:\\.|[^"\\])*)"|'((?:\\.|[^'\\])*)')|url\(\s*(?:"((?:\\.|[^"\\])*)"|'((?:\\.|[^'\\])*)'|((?:\\.|[^)"'\\])*))\s*\)|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/gi;
        return text.replace(token,(all,imp,a,b,c,d,e,pos)=>{
            let raw = a??b??c??d??e;
            if (raw===undefined) return all;
            raw = raw.trim().replace(/\\([() '"\\])/g,'$1');
            if (/^(?:data:|#)/i.test(raw)) return all;
            const isImport = imp || /@import\s*$/i.test(text.slice(Math.max(0,pos-40),pos));
            const local = reference(raw,false,isImport?'css':'bin');
            return (imp || '')+'url("'+local.replace(/["\\\r\n]/g,encodeURIComponent)+'")';
        });
    }
    if (kind==='css') return result(css(source));
    const doc = document.implementation.createHTMLDocument('');
    doc.documentElement.innerHTML = source.replace(/^\s*<!doctype[^>]*>/i,'');
    const baseTag = doc.querySelector('base[href]');
    if (baseTag) { try {base = new URL(baseTag.getAttribute('href'),url).href;} catch {} }
    if (doc.querySelector('input[type=password]') && !input.first)
        throw new Error('Possible sign-in page');
    const html = source.match(/<html\b([^>]*)>/i);
    if (html) {
        const tpl = doc.createElement('template');
        tpl.innerHTML = '<div '+html[1]+'></div>';
        for (const name of ['lang','dir','class','id','style'])
            if (tpl.content.firstElementChild?.hasAttribute(name))
                doc.documentElement.setAttribute(name,tpl.content.firstElementChild.getAttribute(name));
    }
    for (const n of doc.querySelectorAll('script[src]')) reference(n.getAttribute('src'),false,'js');
    for(const n of doc.querySelectorAll('script[type="module"]')) {
        if(!n.hasAttribute('src')) discoverModules(n.textContent);
    }
    for(const n of doc.querySelectorAll('link[href]')) {
        const rel=n.getAttribute('rel')||'';
        if(/\b(?:prefetch|preload|modulepreload|manifest|sitemap|apple-touch-icon)\b/i.test(rel))
        {
            const as=(n.getAttribute('as')||'').toLowerCase();
            const page=as==='document'||(!as&&/prefetch/i.test(rel));
            reference(n.getAttribute('href'),page,/sitemap/i.test(rel)?'xml':/modulepreload/i.test(rel)?'js':as==='style'?'css':'bin');
        }
        if(/\b(?:next|prev|alternate)\b/i.test(rel)) reference(n.getAttribute('href'),true);
    }
    const embeds=new Map();
    for(const n of doc.querySelectorAll('iframe[src],frame[src],object[data],embed[src]')) {
        const href=n.getAttribute('data')||n.getAttribute('src');
        const local=reference(href,/frame$/.test(n.localName));
        if(local) {
            const a=doc.createElement('a'); embeds.set(a,local);
            a.textContent=n.getAttribute('title')||'Open embedded file';
            n.replaceWith(a);
        }
    }
    for(const n of doc.querySelectorAll('meta[property="og:image"],meta[name="twitter:image"]')) reference(n.getAttribute('content'));
    doc.querySelectorAll('base,script,noscript,iframe,frame,object,embed,meta[http-equiv],meta[charset],meta[name*="csrf" i],input[type=hidden],template').forEach(n=>n.remove());
    function srcset(value) {
        const list=[];
        const pattern = /(?:^|,\s*)(data:[^\s]+|[^\s,]+)(?:\s+([0-9.]+[wx]))?(?=\s*(?:,|$))/gi;
        for (const m of value.trim().matchAll(pattern)) {
            const file=reference(m[1]);
            if (file) list.push(file+(m[2]?' '+m[2]:''));
        }
        return list.join(', ');
    }
    for (const n of doc.querySelectorAll('*')) {
        const tag = n.localName;

        for (const a of n.getAttributeNames()) {
            if (/^(?:on|nonce$|integrity$|crossorigin$|target$|ping$|action$|formaction$|srcdoc$|autoplay$|data-(?:token|csrf|password))/i.test(a)) n.removeAttribute(a);
        }
        if (tag==='link' && !/\b(?:stylesheet|icon)\b/i.test(n.getAttribute('rel')||'')) {n.remove();continue;}
        if (tag==='style') n.textContent=css(n.textContent);
        if (n.hasAttribute('style')) n.setAttribute('style',css(n.getAttribute('style')));
        if (tag==='textarea') n.textContent='';
        if (['input','button','select','textarea'].includes(tag)) {
            n.setAttribute('disabled',''); n.removeAttribute('value'); n.removeAttribute('checked');
        }
        for(const name of ['data-lazy-src','data-original','data-src','data-background','data-bg']) {
            if(n.hasAttribute(name)) {
                const value=n.getAttribute(name);
                if(['img','video','audio','source'].includes(tag) && name!=='data-background' && name!=='data-bg') {
                    if(n.hasAttribute('src'))reference(n.getAttribute('src'));
                    n.setAttribute('src',value);
                } else if (value && /^([./]|https?:)/i.test(value)) reference(value);
                n.removeAttribute(name);
            }
        }
        if(n.hasAttribute('data-lazy-srcset')) n.setAttribute('data-srcset',n.getAttribute('data-lazy-srcset'));

        if (n.hasAttribute('data-srcset')) n.setAttribute('srcset',n.getAttribute('data-srcset'));
        if (n.hasAttribute('srcset')) {
            const list=srcset(n.getAttribute('srcset'));
            if (list) n.setAttribute('srcset',list); else n.removeAttribute('srcset');
        }
        for (const attr of ['href','xlink:href','src','poster','background']) {
            if (!n.hasAttribute(attr)) continue;
            const link = (tag==='a'||tag==='area') && attr!=='src' && !n.hasAttribute('download');
            const hint = tag==='link' && /stylesheet/i.test(n.getAttribute('rel'))?'css':'bin';
            const dest = reference(n.getAttribute(attr),link,hint);
            if (dest) n.setAttribute(attr,dest); else n.removeAttribute(attr);
        }
        for (const attr of ['data-src','data-original','data-srcset','loading']) n.removeAttribute(attr);
    }
    for (const [a,path] of embeds) a.setAttribute('href',path);
    // Only try the standard sitemap once, from the starting origin. A missing
    // optional sitemap does not count against the user's archive.
    if(input.first && input.findSitemap) {
        const mapURL=new URL('/sitemap.xml',root);
        if(!cache.seen.has(keyFor(mapURL)) && !pending.has(keyFor(mapURL))) {
            const before=added.length;
            reference(mapURL.href,false,'xml');
            if(added.length>before) added[before].optionalMap=true;
        }
    }
    const meta = doc.createElement('meta');
    meta.httpEquiv='Content-Security-Policy';
    meta.content="default-src 'none'; img-src file: data:; style-src file: 'unsafe-inline'; font-src file: data:; media-src file: data:; form-action 'none'; base-uri 'none'";
    const charset=doc.createElement('meta');charset.setAttribute('charset','utf-8');
    doc.head.prepend(charset,meta);
    return result('<!doctype html>\n'+doc.documentElement.outerHTML);
}
