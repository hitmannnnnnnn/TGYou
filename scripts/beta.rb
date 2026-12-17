def manage_beta(app)
  builds = api("builds?filter[app]=#{app}&limit=200")
  groups = api("betaGroups?filter[app]=#{app}&limit=200")
  external = groups.reject { |g| g['attributes']['isInternalGroup'] }
  if ENV['BETA_MODE']=='publish'
    # 定时发布只处理已指定的那一版，审核资料由负责人在苹果后台填写。
    if ENV['GITHUB_EVENT_NAME']=='schedule'
      require 'time'
      return if Time.now.utc > Time.iso8601(ENV.fetch('BETA_UNTIL'))
    end
    group=external.find { |g| g['attributes']['name']=='TGYou 外部测试' } or abort '未找到外测组'
    return if group['attributes']['publicLinkEnabled']
    # 已经手动关闭的链接不可再次自动开放。
    return unless group['attributes']['publicLink'].to_s.empty?
    selected=builds.select { |b| b['attributes']['version']==ENV.fetch('BUILDS') }
    abort '找不到唯一构建' unless selected.size==1
    build=selected.first
    a=build.fetch('attributes')
    return if a['expired'] || a['processingState']!='VALID' || a['buildAudienceType']!='APP_STORE_ELIGIBLE'
    id=build.fetch('id')
    version=api("builds/#{id}/preReleaseVersion")['attributes']['version']
    abort '目标版本不一致' unless version==ENV.fetch('BETA_VERSION')
    path="betaGroups/#{group.fetch('id')}"
    members=api("#{path}/builds?limit=200").reject { |b| b['attributes']['expired'] }
    abort '外测组构建不匹配' unless members.map { |b| b['id'] }==[id]
    state=api("builds/#{id}/buildBetaDetail")['attributes']['externalBuildState']
    puts "BETA external_state=#{state}"
    if state=='READY_FOR_BETA_SUBMISSION'
      review=api("apps/#{app}/betaAppReviewDetail")['attributes']
      return unless review['demoAccountRequired']==true &&
        %w[contactFirstName contactLastName contactEmail contactPhone demoAccountName demoAccountPassword].all? { |k| !review[k].to_s.strip.empty? }
      return unless api("apps/#{app}/betaAppLocalizations").any? { |l| %w[feedbackEmail description].all? { |k| !l['attributes'][k].to_s.strip.empty? } }
      result=api('betaAppReviewSubmissions',{type:'betaAppReviewSubmissions',relationships:{build:{data:{type:'builds',id:id}}}})
      puts "BETA submitted=#{result['attributes']['betaReviewState']}"
      return
    end
    return unless %w[BETA_APPROVED READY_FOR_BETA_TESTING IN_BETA_TESTING].include?(state)
    review=api("builds/#{id}/betaAppReviewSubmission")
    return unless review && review['attributes']['betaReviewState']=='APPROVED'
    result=api(path,{type:'betaGroups',id:group['id'],attributes:{publicLinkEnabled:true}},Net::HTTP::Patch)
    abort '未能开放链接' unless result['attributes']['publicLinkEnabled']
    puts "BETA public_link=#{result['attributes']['publicLink']}"
    return
  end
  puts "BETA groups=#{groups.size} external=#{external.size}"
  if ENV['BETA_MODE']=='inspect'
    api("apps/#{app}/buildUploads?limit=100").first(5).each do |upload|
      attrs=upload.fetch('attributes')
      state=attrs['state']
      state={'state'=>state} unless state.is_a?(Hash)
      codes=Array(state['errors']).map { |item| item['code'] }
      puts "BETA upload=#{attrs['cfBundleShortVersionString']}(#{attrs['cfBundleVersion']}) state=#{state['state']} errors=#{codes.join(',')}"
    end
  end
  builds.each do |b|
    a=b.fetch('attributes')
    puts "BETA build=#{a['version']} state=#{a['processingState']} expired=#{a['expired']} audience=#{a['buildAudienceType']}"
    next if a['expired']
    detail=api("builds/#{b['id']}/buildBetaDetail")['attributes']
    puts "BETA internal=#{detail['internalBuildState']} external=#{detail['externalBuildState']}"
  end
  if ENV['BETA_MODE']=='expire'
    numbers=ENV.fetch('BUILDS').split(',')
    targets=builds.select { |b| numbers.include?(b['attributes']['version']) }
    abort '请核对构建号' unless targets.size==numbers.size && numbers.all? { |n| n.match?(/\A\d+\z/) }
    targets.each do |b|
      next if b['attributes']['expired']
      result=api("builds/#{b['id']}",{type:'builds',id:b['id'],attributes:{expired:true}},Net::HTTP::Patch)
      puts "BETA retired=#{b['attributes']['version']} expired=#{result['attributes']['expired']}"
    end
    return
  end
  mode=ENV.fetch('BETA_MODE')
  abort '无效操作' unless %w[inspect prepare distribute].include?(mode)
  if mode!='inspect'
    name='TGYou 外部测试'
    group=external.find { |g| g['attributes']['name']==name }
    group ||= api('betaGroups',{type:'betaGroups',attributes:{name:name,isInternalGroup:false,publicLinkEnabled:false},
      relationships:{app:{data:{type:'apps',id:app}}}})
    abort '分组类型异常' unless group['attributes']['isInternalGroup']==false
    puts "BETA external_group_ready=true"
    locales=api("apps/#{app}/betaAppLocalizations")
    if locales.empty?
      api('betaAppLocalizations',{type:'betaAppLocalizations',attributes:{locale:'zh-Hans',
        description:'TGYou 是面向天津工业大学学生的非官方校园助手，可查看课程表、查询空闲教室和考试安排，并使用桌面小组件。登录需要有效的教务账号。'},
        relationships:{app:{data:{type:'apps',id:app}}}})
    end
  end
  review=api("apps/#{app}/betaAppReviewDetail")['attributes']
  %w[contactFirstName contactLastName contactEmail contactPhone demoAccountRequired demoAccountName demoAccountPassword notes].each do |key|
    puts "BETA #{key}=#{key=='demoAccountRequired' ? review[key] : !review[key].to_s.empty?}"
  end
  locales=api("apps/#{app}/betaAppLocalizations")
  locales.each do |loc|
    a=loc['attributes']
    puts "BETA locale=#{a['locale']} description=#{!a['description'].to_s.empty?} feedback=#{!a['feedbackEmail'].to_s.empty?}"
  end
  return unless mode=='distribute'
  selected=builds.select { |b| b['attributes']['version']==ENV.fetch('BUILDS') }
  abort '请指定唯一有效构建号' unless selected.size==1
  build=selected.first
  id=build.fetch('id')
  a=build.fetch('attributes')
  abort '构建不可外测' unless a['processingState']=='VALID' && !a['expired'] && a['buildAudienceType']=='APP_STORE_ELIGIBLE'
  notes=api("builds/#{id}/betaBuildLocalizations")
  unless notes.any? { |n| n['attributes']['locale']=='zh-Hans' }
    api('betaBuildLocalizations',{type:'betaBuildLocalizations',attributes:{locale:'zh-Hans',
      whatsNew:'请测试教务登录、课表同步、今日课程小组件，以及切换日期和教学楼时的空闲教室查询。反馈时请注明机型、系统版本与复现步骤，截图请遮挡个人信息。'},
      relationships:{build:{data:{type:'builds',id:id}}}})
  end
  path="betaGroups/#{group.fetch('id')}"
  unless api("#{path}/builds?limit=200").any? { |b| b['id']==id }
    api("#{path}/relationships/builds",[{type:'builds',id:id}])
  end
  puts 'BETA associated=true'
  state=api("builds/#{id}/buildBetaDetail")['attributes']['externalBuildState']
  puts "BETA external_state=#{state}"
  return if %w[WAITING_FOR_BETA_REVIEW IN_BETA_REVIEW IN_BETA_TESTING READY_FOR_BETA_TESTING].include?(state)
  abort '请核对外部审核状态' unless state=='READY_FOR_BETA_SUBMISSION'
  abort '待填写反馈邮箱和说明' unless locales.any? { |l| %w[feedbackEmail description].all? { |k| !l['attributes'][k].to_s.empty? } }
  fields=%w[contactFirstName contactLastName contactEmail contactPhone]
  fields += %w[demoAccountName demoAccountPassword] if review['demoAccountRequired']
  abort '待填写审核联系信息或演示方式' if review['demoAccountRequired'].nil? || fields.any? { |k| review[k].to_s.empty? }
  result=api('betaAppReviewSubmissions',{type:'betaAppReviewSubmissions',relationships:{build:{data:{type:'builds',id:id}}}})
  puts "BETA submitted=#{result['attributes']['betaReviewState']}"
end
