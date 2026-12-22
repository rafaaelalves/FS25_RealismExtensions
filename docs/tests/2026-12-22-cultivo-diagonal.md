# Cultivo diagonal e duas recargas · simulação em Lua

**Resultado com a #2164** — o arquivo de observações descartou as 22 células que tocavam a faixa trabalhada e conservou os códigos das 42 restantes. A verificação mede o conteúdo dos registros do RE. A profundidade real, o reparo visual e a capacidade de semear ainda precisam ser verificados no FS25.

[Resultado do sensor no jogo](2026-12-22-fine-raios.md) · [Plano de lançamento](../superpowers/plans/2026-12-17-re-singleplayer.md)

## Cenário

O teste usa um bloco de 8 × 8 células com códigos distintos e uma operação diagonal de cultivo. Há registros em três estados, já confirmados, pendentes e em importação. O resultado esperado usa os índices das células na diagonal e nas duas diagonais adjacentes, independentemente do algoritmo de interseção do mod.

1. Um aviso de trabalho com área processada zero conserva os dados. O evento válido remove as observações da área trabalhada e invalida o recorte de 5 × 5 sobreposto. Um segundo recorte distante sobrevive.
2. Após o cultivo, a primeira recarga é seguida de uma gravação antes da comparação incremental. Na segunda recarga, as mesmas 42 células preservam os valores individuais. As 22 removidas não reaparecem.
3. Ao simular a perda posterior de um código do recorte distante, a leitura FINE sem impacto não permite restauração física. O teste usa deliberadamente o mesmo retorno para códigos diferentes. No jogo, a #2164 mediu a resposta pareada apenas em pontos com código 32.

O teste independente passou no código [12670ab](https://github.com/rafaaelalves/FS25_RealismExtensions/tree/12670ab60d9523e753bab5b272a45e80afc65236) e nos scripts extraídos do ZIP oficial. Também detectou sete alterações deliberadas em cópias temporárias. Três omitiram a invalidação em cada estado, uma removeu todo o retângulo, outra preservou o recorte sobreposto, uma perdeu os dados ao gravar cedo e a última aceitou candidatos brutos como prova física. A suíte original da compilação continua com 103 testes. O exemplo abaixo foi executado à parte.

## Reprodução local para desenvolvimento

Salvar o bloco abaixo em `terrain_fine_work_reload_harness.lua` na raiz da revisão indicada e executar `lua5.4 terrain_fine_work_reload_harness.lua`. A saída termina com `OK: diagonal 22/64, preservadas 42/64, duas recargas, sem autorização física`. O teste usa uma representação em memória do XML e nenhum arquivo de carreira.

<details>
<summary>Teste independente em Lua 5.4</summary>

```lua
-- Executar com Lua 5.4 na raiz do RE 12670ab. Todo o XML fica em memória.
-- O terreno e os eventos são sintéticos. Nenhuma ação do jogador é necessária.
local function moduleFile(name) return dofile("scripts/terrain/Terrain"..name..".lua") end
moduleFile("FineDensityObservation")
local O=RealismExtensionsTerrainFineDensityObservation
local W=moduleFile("FineDensityWitness")
local R=moduleFile("FineRegionalCapture")
local P=moduleFile("PassTracker")
local Q=moduleFile("WheelCollisionProbe")
local files,pair={},"a"
local info={isValid=true,mapId="test",savegameDirectory="memory"}
local m={missionInfo=info,terrainRootNode=7,terrainSize=32,time=0,getFarmId=function()return 1 end}
g_currentMission=m;g_server={};g_terrainNode=7
g_farmlandManager={getFarmlandOwner=function() return 1 end,getFarmlandIdAtWorldPosition=function() return 2 end}
local scope={farm=1,farmland=2,mission=m,manager=g_farmlandManager}
RealismExtensionsTerrainCareerMainAdmission={copySession={continuous=true,mission=m,scope=scope}}
RealismExtensionsLoadedContactRegistry={overlapsCircle=function()return false end}
RealismExtensionsTerrainPersistence={inspectSavePair=function()return "MATCHED",pair end}
local function xml(path,fields)
    local h={}
    for _,k in ipairs({"Int","String","Bool"}) do
        h["set"..k]=function(_,key,v)fields[key]=v end
        h["get"..k]=function(_,key)return fields[key] end
    end
    function h:save()files[path]=fields;return true end
    function h:delete()end
    return h
end
XMLFile={create=function(_,path)return xml(path,{})end,load=function(_,path)return xml(path,assert(files[path]))end}
function fileExists(path)return files[path]~=nil end

-- O NO_HIT observado na #2164 é simulado também nos códigos alterados.
-- Isso testa uma proteção. A #2164 mediu somente pontos com código 32.
local raw,attempts={},0
local reader={mission=m,terrain=7,size=32,resolution=256,step=.125}
function reader:read(ix,iz)
    return raw[ix..":"..iz] or 32,(ix+.5)/8-16,(iz+.5)/8-16
end
reader.readRaw=reader.read
function reader:writeLowSix() attempts=attempts+1;error("escrita indevida") end
function getTerrainHeightAtWorldPos()return 151.3694 end
CollisionFlag={TERRAIN=256,TERRAIN_DISPLACEMENT=1024}
function raycastClosest(x,y,z,dx,dy,dz,len,cb,obj,mask)
    if mask==1024 then return 0 end
    assert(mask==256)
    obj[cb](obj,7,x,151.3694,z,y-151.3694,0,1,0,0,7,true)
    return 1
end
local probe=Q.diagnoseRayPair(7,.3125,.3125,151.3694)
assert(probe:find("mainRay=OK",1,true) and probe:find("fineRay=NO_HIT",1,true))
assert(probe:find("fineY=NA fineCount=0 fineHits=0",1,true))
local function start()
    P.reset()
    assert(R.start(reader) and W.start(reader))
end
local function tick(ms)
    m.time=m.time+ms
    R.update()
    W.updateRayDiagnostics()
end
local function settle()
    tick(2600)
    for i=1,8 do tick(20) end
    assert(not R.active.loaded and R.active.pendingCount==0)
end
local function mark(z,width)
    local ctx={grounded=true,soilContact=true,hardFrozen=false,physicalGroundWetness=.89}
    local footprint={supportWidthM=width,footprintLengthM=.1}
    local path={state="CONTINUOUS",pathContinuous=true,completeCoverage=true}
    return R.observe(ctx,footprint,.0625,z,.9375,z,path)
end
local function record(x)
    local before=assert(O.capture(reader,x,130))
    raw[x..":130"]=0
    local after=assert(O.capture(reader,x,130))
    assert(W.observe(reader,x,130,before,after,assert(O.capture(reader,x,130)),true))
end
local function save(id,expectedRegional,expectedWitness)
    pair=id
    local ok,n=R.save(info,pair)
    assert(ok and n==expectedRegional,"contagem regional incorreta em "..id)
    ok,n=W.save(info,pair)
    assert(ok and n==expectedWitness,"recorte incorreto em "..id)
end
local function reload()
    start()
    assert(R.load(info) and W.load(info))
    assert(#W.replayPlan()==0,"sem evidência física")
    assert(attempts==0)
end

start()
local expected={}
for i=0,63 do
    expected[i]=(i*11+3)%128
    raw[(128+i%8)..":"..(128+math.floor(i/8))]=expected[i]
end
record(130);record(155)
assert(mark(.5,1)==64)
settle()
save("a",64,2)
reload()
-- Uma linha está confirmada e outra pendente. As demais aguardam importação.
assert(mark(.0625,.1)==8)
tick(2600)
assert(mark(.9375,.1)==8)
local state=R.active
local k="16:16"
assert(state.loaded and state.loaded.byKey[k].values[36] and state.pending[k].slots[63])
assert(state.tiles[k].values[0])
local op={vehicle={},operationKind="CULTIVATOR",physicallyWorking=true,
    processedArea=0,speedKph=4,nowMs=m.time,geometry={xs=0,zs=0,ux=1,uz=1,vx=-.05,vz=.05}}
P.observe(op)
assert(#W.active.loaded==2 and state.pending[k].slots[63])
op.processedArea=.1
assert(P.observe(op))
assert(#W.active.loaded==1 and W.active.loaded[1].patch.ix==155,"recorte sobreposto mantido ou distante perdido")
assert(state.pending[k] and not state.pending[k].slots[63] and state.pending[k].slots[56],"pendência incorreta")
assert(not state.tiles[k].values[0] and state.tiles[k].values[7],"faixa confirmada incorreta")
assert(not state.loaded.byKey[k].values[36] and state.loaded.byKey[k].values[32],"importação incorreta")
-- Com o contato nas bordas, a diagonal e as duas diagonais adjacentes
-- tocam o implemento. Expectativa independente do cálculo SAT do mod.
local function check()
    assert(R.active.count==1 and R.active.tiles[k])
    local values=R.active.tiles[k].values
    local n=0
    for i=0,63 do
        local dx,dz=i%8,math.floor(i/8)
        if math.abs(dx-dz)<=1 then
            assert(values[i]==nil,"ressurgiu célula trabalhada "..i)
        else
            assert(values[i]==expected[i],"perda fora da faixa "..i)
            n=n+1
        end
    end
    assert(n==42 and attempts==0)
end
settle();check()
save("b",42,1)
reload()
-- Salvar cedo, antes da primeira atualização, não pode ressuscitar a faixa.
assert(R.active.stats.loaded==42 and R.active.count==0)
save("c",42,1)
assert(R.active.stats.earlySaveCarried==42)
reload()
settle();check()
assert(#W.active.loaded==1 and W.active.loaded[1].patch.ix==155)
-- Perder o código do recorte distante não dá autorização de escrita física.
raw["155:130"]=32
reload()
local candidates=assert(W.replayPlan(true))
assert(#candidates==1 and candidates[1].ix==155 and candidates[1].authorizesNativeWrite==false)
assert(#W.replayPlan()==0 and attempts==0)
print("OK: diagonal 22/64, preservadas 42/64, duas recargas, sem autorização física")
```

</details>
