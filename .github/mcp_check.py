import json,os,subprocess,sys
sys.stdout.reconfigure(encoding='utf-8')
cfg=json.load(open(os.path.join(os.environ['LOCALAPPDATA'],'TaskApp','mcp-servers.json'),encoding='ascii'))['mcpServers']
def start(c):
    p=subprocess.Popen([c['command']]+c['args'],env=dict(os.environ,**c.get('env',{})),stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,encoding='utf-8')
    n=[0]
    def rpc(m,params):
        n[0]+=1; p.stdin.write(json.dumps({'jsonrpc':'2.0','id':n[0],'method':m,'params':params})+'\n'); p.stdin.flush()
        while True:
            line=p.stdout.readline()
            if not line: raise SystemExit('connector closed')
            r=json.loads(line)
            if r.get('id')==n[0]: return r['result']
    rpc('initialize',{'protocolVersion':'2025-06-18','capabilities':{},'clientInfo':{'name':'t','version':'1'}})
    p.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n'); p.stdin.flush()
    print(c['command'],len(rpc('tools/list',{})['tools']),'tools')
    return p,rpc
def call(rpc,name,a):
    r=rpc('tools/call',{'name':name,'arguments':a}); print(name,'ERR' if r.get('isError') else 'ok',r['content'][0]['text'][:150].replace('\n',' '))
    if r.get('isError'): raise SystemExit(1)
    return r.get('structuredContent')
p,rpc=start(cfg['vikunja'])
def first_id(o): return int(__import__('re').search(r'"id": (\d+)',json.dumps(o)).group(1))
pr=first_id(call(rpc,'projects_create',{'title':'בדיקה'}))
t=first_id(call(rpc,'tasks_create',{'projectId':pr,'title':'לשלוח דוח','dueDate':'2026-12-30T12:00:00Z'}))
call(rpc,'tasks_list',{}); call(rpc,'tasks_complete',{'id':t}); p.kill()
p,rpc=start(cfg['outlook']); p.kill()
