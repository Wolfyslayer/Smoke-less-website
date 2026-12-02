import { useEffect, useState } from 'react'
import { SiteNavigation } from './SiteNavigation'
import { useSiteLocale } from './SiteLocale'
import { ArrowRight, ChevronRight, Download, FlaskConical, BookOpen, LifeBuoy, LayoutGrid, UserRound, Sun, Moon, Layers } from 'lucide-react'
import './hub.css'

export default function Hub(){
  const {language,tr} = useSiteLocale()
  const [theme,setTheme] = useState<'dark'|'light'>(()=>{try{return localStorage.getItem('wolfyslayer:hub-theme')==='light'?'light':'dark'}catch{return 'dark'}})
  useEffect(()=>{document.title=tr('Wolfyslayer – Projekt & verktyg','Wolfyslayer – Projects & tools');document.documentElement.lang=language},[language,tr])
  const changeTheme=()=>setTheme(old=>{const next=old==='dark'?'light':'dark';try{localStorage.setItem('wolfyslayer:hub-theme',next)}catch{}return next})
  const projects = [
    {id:'smoke',name:'Smoke Less',asset:'smoke-less',href:'/smoke-less/',description:tr('Din väg till ett rökfritt liv.','Your path to a smoke-free life.')},
    {id:'vape',name:'Vape Calculator',asset:'vape-calculator',href:'/vape-calculator/',description:tr('Beräkningar och DIY-recept.','Calculations and DIY recipes.')},
    {id:'shadow',name:'ShadowSlayers',asset:'shadowslayers',href:'/shadow-slayers/',description:tr('Discord och communityhantering.','Discord and community management.')}
  ]
  const links = [
    {icon:Download,label:tr('Ladda ner Smoke Less','Download Smoke Less'),href:'/smoke-less/#/download'},
    {icon:FlaskConical,label:tr('Betaprogrammet','Beta program'),href:'/smoke-less/beta/'},
    {icon:BookOpen,label:tr('Vape Calculator guide','Vape Calculator guide'),href:'/vape-calculator/'},
    {icon:LifeBuoy,label:tr('Support','Support'),href:'/smoke-less/#/support'}
  ]
  return <div className={'wolf-hub hub-theme-'+theme}>
    <a className="hub-skip" href="#hub-content">{tr('Hoppa till innehållet','Skip to content')}</a>
    <SiteNavigation section="hub" theme={theme}/>
    <main id="hub-content" className="hub-main">
      <div className="hub-topline"><span className="hub-eyebrow">WOLFYSLAYER / DIGITAL</span><button className="hub-theme-button" type="button" onClick={changeTheme} aria-label={theme==='dark'?tr('Byt till ljust tema','Switch to light theme'):tr('Byt till mörkt tema','Switch to dark theme')}>{theme==='dark'?<Sun size={18}/>:<Moon size={18}/>} {theme==='dark'?tr('Ljust','Light'):tr('Mörkt','Dark')}</button></div>
      <section className="hub-hero">
        <div className="hub-hero-copy"><span className="hub-pill">WOLFYSLAYER</span><h1>{tr('Ett hem för','One home for')} <em>{tr('våra projekt.','our projects.')}</em></h1><p>{tr('Appar, verktyg och digitala tjänster utvecklade av Wolfyslayer.','Apps, tools and digital services developed by Wolfyslayer.')}</p><div className="hub-actions"><a className="hub-explore" href="#projects"><LayoutGrid size={18}/>{tr('Utforska projekten','Explore projects')}<ArrowRight size={18}/></a><a className="hub-secondary" href="/account/"><UserRound size={18}/>{tr('Mitt konto','My account')}</a></div></div>
        <div className="hub-art" aria-hidden="true"><img src="/assets/brand/wolfyslayer/logo-transparent.webp" alt="" width={320} height={320}/></div>
      </section>
      <section id="projects" className="hub-projects" aria-label={tr('Våra projekt','Our projects')}>
        <h2 className="hub-section-title">{tr('Våra projekt','Our projects')}</h2>
        <div className="hub-card-grid">{projects.map(project=><a key={project.id} className={'hub-card hub-'+project.id} href={project.href}><img className="hub-card-icon" src={'/assets/brand/'+project.asset+'/logo-transparent.webp'} alt="" width={64} height={64}/><div className="hub-card-copy"><h3>{project.name}</h3><p>{project.description}</p></div><ChevronRight className="hub-chevron" size={22}/></a>)}</div>
      </section>
      <div className="hub-info-grid">
        <section className="hub-panel"><h2><Layers size={22}/>{tr('Utforska vidare','Explore further')}</h2><a className="hub-list-row" href="/smoke-less/#/changelog"><span className="hub-project-tag hub-smoke">Smoke Less</span><span><strong>{tr('Versionshistorik','Changelog')}</strong><small>{tr('Se vad som förändrats i appen.','See what has changed in the app.')}</small></span><ChevronRight size={18}/></a><a className="hub-list-row" href="/vape-calculator/"><span className="hub-project-tag hub-vape">Vape Calculator</span><span><strong>{tr('Verktyg och recept','Tools and recipes')}</strong><small>{tr('Utforska kalkylatorerna.','Explore the calculators.')}</small></span><ChevronRight size={18}/></a><a className="hub-list-row" href="/shadow-slayers/dashboard/"><span className="hub-project-tag hub-shadow">ShadowSlayers</span><span><strong>Dashboard</strong><small>{tr('Hantera din Discord-server.','Manage your Discord server.')}</small></span><ChevronRight size={18}/></a></section>
        <section className="hub-panel"><h2><LayoutGrid size={22}/>{tr('Snabblänkar','Quick links')}</h2><div className="hub-quick-links">{links.map(({icon:Icon,label,href})=><a key={href} href={href}><Icon size={20}/><span>{label}</span><ChevronRight size={18}/></a>)}</div></section>
      </div>
    </main>
    <footer className="hub-footer"><span>© {new Date().getFullYear()} Wolfyslayer</span><span>{tr('Digitala projekt, samlade på ett ställe.','Digital projects, all in one place.')}</span><a href="mailto:contact@wolfyslayer.online">contact@wolfyslayer.online</a></footer>
  </div>
}
