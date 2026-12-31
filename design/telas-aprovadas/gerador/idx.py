import json,os,glob
O=os.environ['S']+'/out/project/'
PC=[('Entrar na conta',['Main:Entrar','EntrarConta:Conta','EntrarErro:Senha incorreta','EntrarCriar:Primeira vez']),('Lixeira',['Lixeira:Lixeira','LixeiraEsvaziar:Esvaziar','LixeiraVazia:Vazia']),('Fila de envios',['Envios:Enviando','EnviosPronto:Tudo enviado']),('Sem conexão',['SemConexao:Sem conexão','SemConexaoVoltando:A conexão voltou','SemConexaoFoto:Arquivo que só está no servidor','Conflito:Mudou nos dois aparelhos']),('Aparelhos',['Dispositivos:Aparelhos','DispositivosDesconectar:Desconectar']),('Ajustes',['Ajustes:Geral','AjustesNestePC:Neste PC','AjustesAvisos:Avisos','AjustesServidor:Servidor']),('Atualização',['Atualizacao:Versão nova','AtualizacaoPronta:Pronta para instalar'])]
CE=[('Entrar e lixeira',['CelEntrar:Entrar','CelEntrarConta:Conta','CelLixeira:Lixeira']),('Servidor, envios e sem conexão',['CelServidor:Servidor e atalhos','CelEnvios:Envios','CelSemConexao:Sem conexão','CelServidorSemConexao:Mudanças guardadas','CelSemConexaoFoto:Só no servidor','CelConflito:Mudou nos dois aparelhos']),('Ajustes, aparelhos e atualização',['CelAjustes:Ajustes','CelCamera:Fotos da câmera','CelNesteCelular:Neste celular','CelGeral:Geral','CelAvisos:Avisos','CelDispositivos:Aparelhos','CelAtualizacao:Atualização','CelContaServidor:Servidor'])]
b={};o=[];n={}
for pg,R,w,h in (('pc',PC,1280,880),('cel',CE,360,780)):
    y=0
    for i,(t,l) in enumerate(R):
        n[f'{pg}-{i}']={'kind':'title1','text':t,'x':0,'y':y-250,'w':240,'maxW':max(len(l)*(w+80)-80,1000),'page':pg}
        for j,a in enumerate(l):
            f,tt=a.split(':');f+='.dc.html';b[f]={'x':j*(w+80),'y':y,'w':w,'h':h,'title':tt,'page':pg,'is_interactive':True,**({'expand':'fill'} if pg=='pc' else {'radius':36})};o.append(f)
        y+=h+420
F={os.path.basename(x) for x in glob.glob(O+'*.dc.html')};assert F==set(b),F^set(b)
json.dump({'v':3,'createdOnFiles':{'v':1,'at':'2026-12-31T03:40:00Z'},'title':'Meu drive: telas que faltavam','launch':{'view':'canvas','page':'pc'},'pages':[{'id':'pc','name':'Computador'},{'id':'cel','name':'Celular'}],'boards':b,'order':o,'notes':n,'designSystems':[]},open(O+'canvas.json','w'),ensure_ascii=False)
print(len(o),sum(os.path.getsize(x) for x in glob.glob(O+'*'))//1024,'KB')
