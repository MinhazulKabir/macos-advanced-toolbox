// Executed by WebKit in a separate content world. Work on an inert copy.
function archive(input) {
    const {source, url, root, kind, depth, depthLimit, pageLimit, known, cdns} = input;
    const origin = new URL(root).origin;
    const queue = new Map(known.map((e,i)=>[e.url, {file:e.file, i}]));
    let pages = known.filter(e=>e.page).length;
    const added = [];
    let skipped = 0;
    let base = url;
    const assetExt = /^(?:css|js|mjs|woff2?|ttf|otf|eot|pdf|jpe?g|gif|avif|webp|png|svg|ico|bmp|mp3|wav|webm|mp4|ogg|vtt|json|txt|xml)$/i;
    function reference(raw, page=false, hint='bin') {
        const s = (raw || '').trim();
        if (!s) return '';
        if (s.startsWith('#') || (!page && /^data:(?:image|font|audio|video)\//i.test(s))) return s;
        let u;
        try { u = new URL(s,base); } catch { return ''; }
        if (!/^https?:$/.test(u.protocol) || u.username || u.password || u.href.length>8192) return '';
        const ext = (u.pathname.match(/\.([a-z0-9]+)$/i)||['',''])[1].toLowerCase();
        if (page && assetExt.test(ext)) page = false;
        if (u.origin !== origin && (page || u.protocol!=='https:' || u.port || !cdns.includes(u.hostname))) {
            skipped++; return page ? u.href : '';
        }
        if (/(?:^|[/?&=_-])(?:log[-_]?out|sign[-_]?out|delete|remove|unsubscribe|destroy|checkout|cancel|revoke)(?:$|[./?&=_-])/i.test(u.pathname+u.search)) {
            skipped++; return '';
        }
        const fragment = u.hash;
        u.hash = '';
        const key = u.href;
        if (queue.has(key)) return queue.get(key).file + fragment;
        if ((page && (depth >= depthLimit || pages >= pageLimit)) || queue.size>=20000) {
            skipped++; return page ? key + fragment : '';
        }
        const suffix = page ? 'html' : (hint==='css' ? 'css' : assetExt.test(ext) ? ext : hint);
        const file = (page ? 'p' : 'r') + (known.length+added.length) + '.' + suffix;
        added.push({url:key, file, page, depth:page ? depth+1 : depth});
        queue.set(key,{file});
        if (page) pages++;
        return file + fragment;
    }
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
    if (kind==='css') return {text:css(source),added,skipped};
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
        if (tag==='img' && (n.hasAttribute('data-src')||n.hasAttribute('data-original')))
            n.setAttribute('src',n.getAttribute('data-src')||n.getAttribute('data-original'));
        if (n.hasAttribute('data-srcset')) n.setAttribute('srcset',n.getAttribute('data-srcset'));
        if (n.hasAttribute('srcset')) {
            const list=srcset(n.getAttribute('srcset'));
            if (list) n.setAttribute('srcset',list); else n.removeAttribute('srcset');
        }
        for (const attr of ['href','xlink:href','src','poster','background']) {
            if (!n.hasAttribute(attr)) continue;
            const link = (tag==='a'||tag==='area') && attr!=='src';
            const hint = tag==='link' && /stylesheet/i.test(n.getAttribute('rel'))?'css':'bin';
            const dest = reference(n.getAttribute(attr),link,hint);
            if (dest) n.setAttribute(attr,dest); else n.removeAttribute(attr);
        }
        for (const attr of ['data-src','data-original','data-srcset','loading']) n.removeAttribute(attr);
    }
    const meta = doc.createElement('meta');
    meta.httpEquiv='Content-Security-Policy';
    meta.content="default-src 'none'; img-src file: data:; style-src file: 'unsafe-inline'; font-src file: data:; media-src file: data:; form-action 'none'; base-uri 'none'";
    const charset=doc.createElement('meta');charset.setAttribute('charset','utf-8');
    doc.head.prepend(charset,meta);
    return {text:'<!doctype html>\n'+doc.documentElement.outerHTML,added,skipped};
}
