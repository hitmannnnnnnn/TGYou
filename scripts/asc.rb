require 'openssl'
require 'base64'
require 'net/http'
require 'json'
def encode(data)
  Base64.urlsafe_encode64(data, padding: false)
end
def api(path,body=nil,method=nil)
  now = Time.now.to_i
  jwt = [encode({alg:'ES256',kid:ENV.fetch('KID'),typ:'JWT'}.to_json),encode({iss:ENV.fetch('ISS'),iat:now-10,exp:now+600,aud:'appstoreconnect-v1'}.to_json)].join('.')
  key = OpenSSL::PKey.read(File.read(ENV.fetch('AUTH')))
  sig = OpenSSL::ASN1.decode(key.sign('SHA256',jwt)).value.map{|n| n.value.to_s(2).rjust(32,"\0")}.join
  uri = URI("https://api.appstoreconnect.apple.com/v1/#{path}")
  req=(method || (body ? Net::HTTP::Post : Net::HTTP::Get)).new(uri)
  req['Authorization']="Bearer #{jwt}.#{encode(sig)}"
  if body
    req['Content-Type']='application/json'
    req.body={data:body}.to_json
  end
  res=Net::HTTP.start(uri.host,uri.port,use_ssl:true){|http|http.request(req)}
  unless res.is_a?(Net::HTTPSuccess)
    puts "失败 #{JSON.parse(res.body).fetch('errors',[]).map{|e|e['code']}.join(',')}"
    if path=='betaAppReviewSubmissions'
      JSON.parse(res.body).fetch('errors',[]).each do |e|
        detail=e['detail'].to_s.gsub(/[A-Z0-9._%+-]+@[A-Z0-9.-]+/i,'***').gsub(/[A-Za-z0-9_-]{20,}/,'***')
        puts "审核校验 #{detail[0,600]}"
      end
    end
  end
  abort "API #{path.split('?').first} HTTP #{res.code}" unless res.is_a?(Net::HTTPSuccess)
  return if res.code == '204'
  JSON.parse(res.body).fetch('data')
end
$stdout.sync=true
bundle='com.hitman.tgyou'
app=api("apps?filter[bundleId]=#{bundle}").first or abort '未找到应用'
puts "App ID #{app.fetch('id')}"
if ENV['BETA_MODE']
  require_relative 'beta'
  manage_beta(app.fetch('id'))
  exit
end
if ENV['POLL']
  80.times do |attempt|
    if attempt%4==0
      uploads=api("apps/#{app['id']}/buildUploads?limit=100")
      upload=uploads.find{|u|u['attributes']['cfBundleVersion']==ENV.fetch('BUILD')}
      if upload
        attrs=upload.fetch('attributes')
        state=attrs.fetch('state')
        state={'state'=>state} if state.is_a?(String)
        puts "上传记录 #{attrs['cfBundleShortVersionString']} (#{attrs['cfBundleVersion']}) #{state['state']}"
        (Array(state['errors']) + Array(state['warnings'])).first(8).each do |issue|
          msg=issue['description'].to_s.gsub(/[A-Za-z0-9_-]{20,}/,'***').gsub(/[^[:print:]]/,' ')
          puts "检查 #{issue['code']} #{msg[0,240]}"
        end
        abort '上传处理失败' if state['state']=='FAILED'
      else
        puts '上传记录尚不可见'
      end
    end
    build=api("builds?filter[app]=#{app['id']}&filter[version]=#{ENV.fetch('BUILD')}").first
    if build
      state=build['attributes']['processingState']
      puts "处理状态 #{state}"
      a=build.fetch('attributes')
      puts "检查 uploadedDate=#{a['uploadedDate']} expirationDate=#{a['expirationDate']} expired=#{a['expired']} audience=#{a['buildAudienceType']} encryption=#{a['usesNonExemptEncryption']}"
      abort '苹果处理失败' if %w[FAILED INVALID].include?(state)
      if state=='VALID'
        detail=api("builds/#{build['id']}/buildBetaDetail")['attributes']
        puts "外测 #{detail['externalBuildState']}"
        if ENV['EXTERNAL'] == '1'
          abort '仅限内部测试' if a['buildAudienceType']=='INTERNAL_ONLY'
          abort '需要处理加密声明' if detail['externalBuildState']=='MISSING_EXPORT_COMPLIANCE'
          exit 0
        end
        puts "状态 #{detail['internalBuildState']} 构建 #{build['id']}"
        exit 0 if %w[READY_FOR_BETA_TESTING IN_BETA_TESTING].include?(detail['internalBuildState'])
        if %w[PROCESSING_EXCEPTION EXPIRED].include?(detail['internalBuildState'])
          puts "检查 内部组数量 #{api("betaGroups?filter[app]=#{app['id']}&filter[isInternalGroup]=true").size}"
          puts "检查 分发证书数量 #{api('certificates?filter[certificateType]=DISTRIBUTION').size}"
          item=api("bundleIds?filter[identifier]=#{bundle}").find{|b| b["attributes"]["identifier"]==bundle}
          api("bundleIds/#{item.fetch('id')}/bundleIdCapabilities")
          abort '处理异常'
        end
        abort '需要处理加密声明' if detail['internalBuildState']=='MISSING_EXPORT_COMPLIANCE'
      end
    else
      puts '处理队列等待中'
    end
    abort '处理未完成' if ENV['SINGLE']
    sleep 30
  end
  abort '等待超时，请核对苹果后台'
end
%W[#{bundle} #{bundle}.widget].each do |id|
  item=api("bundleIds?filter[identifier]=#{id}").find{|b| b["attributes"]["identifier"]==id}
  puts "#{id} 注册=#{!!item}"
  if item
    puts api("bundleIds/#{item['id']}/bundleIdCapabilities").map{|x|x['attributes']['capabilityType']}.join(',')
  end
end
puts "分发证书数量 #{api('certificates?filter[certificateType]=DISTRIBUTION').size}"
puts "内部组数量 #{api("betaGroups?filter[app]=#{app['id']}&filter[isInternalGroup]=true").size}"

def provision(bundle)
  require 'fileutils'
  key=OpenSSL::PKey::RSA.new(ENV.fetch('SIGN_RSA'))
  certs=api('certificates?filter[certificateType]=DISTRIBUTION')
  match=certs.find do |c|
    x=OpenSSL::X509::Certificate.new(Base64.decode64(c['attributes']['certificateContent']))
    x.public_key.n==key.n && x.not_after>Time.now
  end
  unless match
    csr=OpenSSL::X509::Request.new
    csr.version=0
    csr.subject=OpenSSL::X509::Name.parse('/CN=TGYou Internal Testing')
    csr.public_key=key.public_key
    csr.sign(key,OpenSSL::Digest::SHA256.new)
    match=api('certificates',{type:'certificates',attributes:{certificateType:'DISTRIBUTION',csrContent:csr.to_pem}})
  end
  cert=OpenSSL::X509::Certificate.new(Base64.decode64(match['attributes']['certificateContent']))
  abort '证书不匹配' unless cert.public_key.n==key.n && cert.subject.to_a.any?{|k,v,*_| k=='OU' && v==ENV.fetch('TEAM')}
  puts "签名证书匹配"
  # 钥匙串需要兼容的 PKCS12 版本，私钥只通过管道传递。
  ssl='/opt/homebrew/opt/openssl@3/bin/openssl'
  IO.popen([ssl,'pkcs12','-export','-legacy','-keypbe','PBE-SHA1-3DES','-certpbe','PBE-SHA1-3DES','-macalg','sha1','-passout','env:PASS','-out',ENV.fetch('P12')],'w') do |io|
    io.write(key.to_pem+cert.to_pem)
  end
  abort '签名容器生成失败' unless $?.success?
  dir=File.expand_path('~/Library/Developer/Xcode/UserData/Provisioning Profiles')
  FileUtils.mkdir_p(dir)
  spec=File.read('project.yml')
  [bundle,bundle+'.widget'].each do |id|
    bid=api("bundleIds?filter[identifier]=#{id}").find{|b| b["attributes"]["identifier"]==id}.fetch('id')
    name="TGYou-#{id}-#{match['id']}"
    name+="-main" if id==bundle
    profile=api("profiles?filter[name]=#{name}").find{|p|p['attributes']['profileState']=='ACTIVE' && p['attributes']['name']==name}
    unless profile
      profile=api('profiles',{type:'profiles',attributes:{name:name,profileType:'IOS_APP_STORE'},
        relationships:{bundleId:{data:{type:'bundleIds',id:bid}},certificates:{data:[{type:'certificates',id:match['id']}]}}})
    end
    a=profile['attributes']
    path="#{dir}/#{a['uuid']}.mobileprovision"
    File.binwrite(path,Base64.decode64(a.fetch('profileContent')))
    ent=IO.popen(['security','cms','-D','-i',path], &:read)
    abort "签名应用标识不匹配 #{id}" unless ent.include?("<string>#{ENV.fetch('TEAM')}.#{id}</string>")
    abort "签名描述文件缺少共享组 #{id}" unless ent.include?('<string>group.com.hitman.tgyou</string>')
    spec.sub!("PRODUCT_BUNDLE_IDENTIFIER: #{id}\n","PRODUCT_BUNDLE_IDENTIFIER: #{id}\n        CODE_SIGN_STYLE: Manual\n        CODE_SIGN_IDENTITY: Apple Distribution\n        DEVELOPMENT_TEAM: #{ENV.fetch('TEAM')}\n        PROVISIONING_PROFILE_SPECIFIER: #{name}\n") or abort '配置缺失'
    File.open(ENV.fetch('PROFILES'),'a'){|f|f.puts "#{id}=#{name}"}
    puts "签名描述文件匹配 #{id}"
  end
  File.write('project.yml',spec)
end

provision(bundle) if ENV['SIGN_RSA']
