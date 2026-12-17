def manage_beta(app)
  builds = api("builds?filter[app]=#{app}&limit=200")
  groups = api("betaGroups?filter[app]=#{app}&limit=200")
  external = groups.reject { |g| g['attributes']['isInternalGroup'] }
  puts "BETA groups=#{groups.size} external=#{external.size}"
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
  abort '未配置分发' unless ENV['BETA_MODE']=='inspect'
  review=api("apps/#{app}/betaAppReviewDetail")['attributes']
  %w[contactFirstName contactLastName contactEmail contactPhone demoAccountRequired demoAccountName demoAccountPassword notes].each do |key|
    puts "BETA #{key}=#{key=='demoAccountRequired' ? review[key] : !review[key].to_s.empty?}"
  end
  api("apps/#{app}/betaAppLocalizations").each do |loc|
    a=loc['attributes']
    puts "BETA locale=#{a['locale']} description=#{!a['description'].to_s.empty?} feedback=#{!a['feedbackEmail'].to_s.empty?}"
  end
end
