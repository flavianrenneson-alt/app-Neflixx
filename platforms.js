window.Platforms=(()=>{const homeEl=document.getElementById("platformsHome");const viewEl=document.getElementById("plateformes");let list=[];let loading=null;let current=null;let state=null;let pendingSlug=null;const fmt=n=>Number(n||0).toLocaleString("fr-FR");const total=p=>(p.movies||0)+(p.tv||0);const esc=s=>escapeHtml(String(s??""));const SORTS=[["popularity.desc","Tendances"],["recent","Nouveautés"],["vote_average.desc","Mieux notés"]];const ARROW='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>';function load(){loading||=api("/api/platforms").then(data=>{list=data.platforms||[];return list}).catch(error=>{loading=null;throw error});return loading}const live=new IntersectionObserver(entries=>{for(const e of entries)e.target.classList.toggle("is-live",e.isIntersecting)},{rootMargin:"80px"});function holoCard(p,i){const logo=p.logo?`<img class="holo-logo" src="${esc(p.logo)}" alt="" loading="lazy" decoding="async">`:`<span class="holo-logo ph">${esc(p.name[0])}</span>`;return`
      <button class="holo" type="button" data-platform="${esc(p.slug)}" style="--c:${esc(p.color)};--i:${i}" aria-label="${esc(p.name)} : ${fmt(total(p))} titres">
        <span class="holo-border"><i></i></span>
        <span class="holo-grid"></span>
        <span class="holo-orb"></span>
        <span class="holo-scan"></span>
        <span class="holo-idx">${String(i+1).padStart(2,"0")}</span>
        ${logo}
        <span class="holo-name">${esc(p.name)}</span>
        <span class="holo-count"><b>${fmt(total(p))}</b> titres</span>
      </button>`}function bindTilt(root){if(!matchMedia("(hover: hover) and (pointer: fine)").matches)return;root.addEventListener("pointermove",e=>{const card=e.target.closest(".holo");if(!card)return;const r=card.getBoundingClientRect();const x=(e.clientX-r.left)/r.width,y=(e.clientY-r.top)/r.height;card.style.setProperty("--ry",((x-.5)*14).toFixed(2)+"deg");card.style.setProperty("--rx",((.5-y)*12).toFixed(2)+"deg");card.style.setProperty("--mx",(x*100).toFixed(1)+"%");card.style.setProperty("--my",(y*100).toFixed(1)+"%")});root.addEventListener("pointerout",e=>{const card=e.target.closest(".holo");if(card&&!card.contains(e.relatedTarget)){card.style.setProperty("--rx","0deg");card.style.setProperty("--ry","0deg")}})}async function renderHome(){if(!homeEl)return;try{await load()}catch{homeEl.hidden=true;return}if(!list.length){homeEl.hidden=true;return}homeEl.innerHTML=`
      <div class="section-head">
        <div>
          <small>Plateformes</small>
          <h2>Choisis ton <b>univers</b></h2>
        </div>
        <div class="plat-home-actions">
          <div class="row-nav plat-nav">
            <button class="icon-btn" type="button" data-dir="-1" aria-label="Précédent"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M15 6l-6 6 6 6"/></svg></button>
            <button class="icon-btn" type="button" data-dir="1" aria-label="Suivant"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M9 6l6 6-6 6"/></svg></button>
          </div>
          <a class="plat-all" href="#plateformes" data-platform=""><span>Tout explorer</span>${ARROW}</a>
        </div>
      </div>
      <div class="plat-dock">${list.map(holoCard).join("")}</div>`;const dock=homeEl.querySelector(".plat-dock");live.observe(dock);bindTilt(dock)}homeEl?.addEventListener("click",e=>{const arrow=e.target.closest("[data-dir]");if(arrow){const dock=homeEl.querySelector(".plat-dock");dock.scrollBy({left:Number(arrow.dataset.dir)*dock.clientWidth*.85,behavior:"smooth"});return}const el=e.target.closest("[data-platform]");if(!el)return;e.preventDefault();open(el.dataset.platform||null)});function open(slug){pendingSlug=slug;if(currentView==="platforms")show();else setView("platforms")}async function show(){if(!viewEl)return;const fromHash=(location.hash.match(/^#plateformes\/([a-z0-9-]+)/)||[])[1];const wanted=pendingSlug||fromHash||current&&current.slug;pendingSlug=null;if(!viewEl.dataset.built){viewEl.innerHTML='<div class="plat-hero"><div class="plat-hero-text"><small>Plateformes</small><h1>Chargement…</h1></div></div>'}try{await load()}catch{viewEl.innerHTML='<div class="plat-empty">Les plateformes sont indisponibles pour le moment. Réessaie dans un instant.</div>';return}if(!viewEl.dataset.built)build();select(list.find(p=>p.slug===wanted)||current||list[0],false)}function build(){viewEl.dataset.built="1";const n=list.length;viewEl.innerHTML=`
      <div class="plat-hero plat-mix">
        <div class="plat-hero-text">
          <small>Plateformes</small>
          <h1>Tous tes <b>univers</b>,<br>un seul écran.</h1>
          <p>Netflix, Prime Video, Disney+, Max… Choisis une plateforme et retrouve tout son catalogue, prêt à lancer ici.</p>
          <div class="plat-stats">
            <div><b>${n}</b><span>Plateformes</span></div>
          </div>
        </div>
        <div class="plat-orbit" style="--n:${n}">
          <div class="orbit-ring r3"></div>
          <div class="orbit-ring r1"></div>
          <div class="orbit-ring r2"></div>
          <div class="orbit-track">
            ${list.map((p,i)=>`<button class="orbit-sat" type="button" data-slug="${esc(p.slug)}" style="--i:${i};--c:${esc(p.color)};--logo:url('${esc(p.logo||"")}')" title="${esc(p.name)}" aria-label="${esc(p.name)}"><span></span></button>`).join("")}
          </div>
          <div class="orbit-core"><img alt=""><b></b></div>
        </div>
      </div>

      <div class="plat-switch">
        ${list.map(p=>`<button type="button" data-slug="${esc(p.slug)}" style="--c:${esc(p.color)}">${p.logo?`<img src="${esc(p.logo)}" alt="" loading="lazy">`:"<i></i>"}<span>${esc(p.name)}</span></button>`).join("")}
      </div>

      <section class="plat-panel" id="platPanel">
        <div class="plat-panel-head">
          <img id="platLogo" alt="">
          <div>
            <h2 id="platName"></h2>
            <p id="platMeta"></p>
          </div>
          <div class="seg" id="platType" role="tablist">
            <button type="button" data-type="movie" class="active" role="tab">Films</button>
            <button type="button" data-type="tv" role="tab">Séries</button>
          </div>
        </div>
        <div class="plat-sorts" id="platSorts">
          ${SORTS.map(([key,label],i)=>`<button type="button" class="chip${i?"":" active"}" data-sort="${key}">${label}</button>`).join("")}
        </div>
        <div class="grid-view" id="platGrid"></div>
        <div class="more-wrap"><button class="btn-ghost" id="platMore" type="button">Voir plus</button></div>
      </section>`;live.observe(viewEl.querySelector(".plat-orbit"));viewEl.addEventListener("click",e=>{const sat=e.target.closest("[data-slug]");if(sat){const p=list.find(x=>x.slug===sat.dataset.slug);if(p&&p!==current)select(p,sat.classList.contains("orbit-sat"));return}const typeBtn=e.target.closest("#platType [data-type]");if(typeBtn&&state&&typeBtn.dataset.type!==state.type)return reload({type:typeBtn.dataset.type});const sortBtn=e.target.closest("#platSorts [data-sort]");if(sortBtn&&state&&sortBtn.dataset.sort!==state.sort)return reload({sort:sortBtn.dataset.sort});if(e.target.closest("#platMore"))loadPage()})}function select(p,scroll){if(!p)return;const changed=p!==current;current=p;const target="/#plateformes/"+p.slug;if(currentView==="platforms"&&location.pathname+location.hash!==target)history.replaceState(null,"",target);viewEl.style.setProperty("--c",p.color);viewEl.querySelector(".plat-mix").style.setProperty("--c",p.color);viewEl.querySelectorAll("[data-slug]").forEach(b=>b.classList.toggle("active",b.dataset.slug===p.slug));const core=viewEl.querySelector(".orbit-core");core.querySelector("img").src=p.logo||"";core.querySelector("b").textContent=p.name;core.classList.remove("swap");void core.offsetWidth;core.classList.add("swap");document.getElementById("platLogo").src=p.logo||"";document.getElementById("platName").textContent=p.name;document.getElementById("platMeta").innerHTML=`<b>${fmt(p.movies)}</b> films · <b>${fmt(p.tv)}</b> séries`;const type=changed?p.tv>p.movies*2?"tv":"movie":state?state.type:"movie";if(changed||!state)reload({type,sort:state?state.sort:"popularity.desc"});const sw=viewEl.querySelector(".plat-switch");const btn=sw&&sw.querySelector('[data-slug="'+p.slug+'"]');if(btn&&sw.clientWidth)sw.scrollTo({left:btn.offsetLeft-(sw.clientWidth-btn.offsetWidth)/2,behavior:"smooth"});if(scroll&&matchMedia("(max-width: 1099px)").matches)document.getElementById("platPanel").scrollIntoView({behavior:"smooth",block:"start"})}function reload(change){state={platform:current,type:"movie",sort:"popularity.desc",...state&&state.platform===current?state:{},...change,page:0,totalPages:1,buffer:[],seen:new Set};viewEl.querySelectorAll("#platType [data-type]").forEach(b=>b.classList.toggle("active",b.dataset.type===state.type));viewEl.querySelectorAll("#platSorts [data-sort]").forEach(b=>b.classList.toggle("active",b.dataset.sort===state.sort));document.getElementById("platGrid").innerHTML="";loadPage()}const columns=grid=>Math.max(1,getComputedStyle(grid).gridTemplateColumns.split(" ").filter(Boolean).length);async function loadPage(){const s=state;const grid=document.getElementById("platGrid");const more=document.getElementById("platMore");if(!s||s.page>=s.totalPages&&!s.buffer.length)return;more.disabled=true;more.textContent="Chargement…";grid.insertAdjacentHTML("beforeend",'<div class="skeleton tmp" style="height:auto;aspect-ratio:2/3"></div>'.repeat(6));try{const cols=columns(grid);const wanted=cols*Math.max(3,Math.ceil(18/cols));while(s.buffer.length<wanted&&s.page<s.totalPages){const data=await api(`/api/tmdb/discover?type=${s.type}&provider=${s.platform.id}&sort=${encodeURIComponent(s.sort)}&page=${s.page+1}`);if(s!==state)return;s.page=data.page;s.totalPages=Math.min(data.totalPages||1,500);for(const m of data.results||[]){if(!m.poster||s.seen.has(m.tmdbId))continue;s.seen.add(m.tmdbId);s.buffer.push(m)}}const shown=grid.querySelectorAll(".tile").length;const last=s.page>=s.totalPages;const count=last?s.buffer.length:Math.floor((shown+s.buffer.length)/cols)*cols-shown;const items=s.buffer.splice(0,Math.max(0,count));grid.querySelectorAll(".tmp").forEach(el=>el.remove());grid.insertAdjacentHTML("beforeend",items.map((m,i)=>tileHtml(m,{delay:i*22})).join(""));if(!grid.querySelector(".tile"))grid.innerHTML='<div class="plat-empty">Rien à afficher pour le moment.</div>'}catch(error){if(s!==state)return;grid.querySelectorAll(".tmp").forEach(el=>el.remove());toast("Impossible de charger ce catalogue")}more.disabled=s.page>=s.totalPages&&!s.buffer.length;more.textContent=more.disabled?"Fin de la liste":"Voir plus"}renderHome();if(typeof currentView!=="undefined"&&currentView==="platforms")show();return{show,open}})();
