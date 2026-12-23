import * as React from "react"
import {useEffect, useState} from "react"
import {createRoot} from "react-dom/client"
import "./style.css"

// Match the incident JSON returned by the API.
type Incident = {id:number, title:string, severity:string, resolved:boolean, createdUtc:string}
// Use the same origin so Nginx can forward requests.
const endpoint = "/api/incidents"
// Hide editing controls outside local development. Nginx enforces public restrictions.
const publicView = !["localhost","127.0.0.1","[::1]"].includes(location.hostname)
function Desk(){
  // Keep the fetched list and search text separate.
  const [items,setItems] = useState<Incident[]>([])
  const [query,search] = useState("")
  const [status,setStatus] = useState("Connecting")
  const [busy,setBusy] = useState(false)
  // Run an optional write before refreshing the dashboard.
  async function refresh(path?:string, data?:FormData){
    setBusy(true)
    try {
      if(path){
        const response = await fetch(path, data ? {
          method:"POST", headers:{"Content-Type":"application/json"},
          body:JSON.stringify(Object.fromEntries(data))
        } : {method:"PUT"})
        // Surface a failed mutation before replacing local state.
        if(!response.ok) throw Error()
      }
      // Read the latest list from the API.
      const result = await fetch(endpoint)
      if(!result.ok) throw Error()
      setItems(await result.json())
      setStatus("Connected")
      return true
    } catch {setStatus("Request failed. Refresh to retry.")}
    finally {setBusy(false)}
  }
  // Load the dashboard when mounted.
  useEffect(()=>{void refresh()},[])
  // Derive counters from the same rows shown below.
  const open = items.filter(i=>!i.resolved)
  return <>
    <header>OPERATIONS / DEV <button disabled={busy} onClick={()=>refresh()}>Refresh</button></header>
    <h1>Incident desk</h1><p role="status">{status}</p>
    <section>{[["Open", open.length],["Critical",open.filter(i=>i.severity==="P1").length],["Resolved",items.length-open.length]].map(([name,count])=>
      <article key={name}>{name}<strong>{count}</strong></article>)}</section>
    {publicView ? <p>Public demo · Read only</p> : <form onSubmit={async e=>{
      e.preventDefault()
      const form=e.currentTarget
      if(await refresh(endpoint,new FormData(form))) form.reset()
    }}>
      <input name="title" aria-label="Incident title" required maxLength={120} pattern=".*\S.*" placeholder="What went wrong?"/>
      <select name="severity" aria-label="Severity" defaultValue="P2"><option>P1</option><option>P2</option><option>P3</option></select>
      <button disabled={busy}>Report incident</button>
    </form>}
    <input aria-label="Search" placeholder="Search latest 100 incidents" onChange={e=>search(e.target.value)}/>
    {items.length===0 && status==="Connected" && <p>No incidents reported.</p>}
    {items.filter(i=>i.title.toLowerCase().includes(query.toLowerCase())).map(i=>
      <div key={i.id}><b>{i.severity}</b><span>{i.title}<small>{new Date(i.createdUtc).toLocaleString()}</small></span>
        {i.resolved?"Resolved":publicView?"Open":<button disabled={busy} onClick={()=>refresh(endpoint+"/"+i.id+"/resolve")}>Resolve</button>}</div>)}
  </>
}
// Attach the React component to the HTML entry point.
createRoot(document.getElementById("root")!).render(<Desk/>)
