#!/bin/ash

##### Functions #####
initialise_script()
{
   OLDIFS="${IFS}"
   login_counter=0
   local icloud_dot_com dns_counter
   log_info "***** boredazfcuk/icloudpd container v1.0.$(cat /opt/build_version.txt) started *****"
   log_info "***** For support, please go here: https://github.com/boredazfcuk/docker-icloudpd *****"
   log_info "$(cat /etc/*-release | grep "^NAME" | cut -d= -f2 | sed 's/"//g') v$(cat /etc/*-release | grep "VERSION_ID" | cut -d= -f2 | sed 's/"//g')"
   log_info "Python version: $(cat /tmp/icloudpd/python_version)"
   log_info "icloud-photos-downloader version: $(cat /tmp/icloudpd/icloudpd_version)"
   lan_ip="$(hostname -i)"
   log_debug "LAN IP Address: ${lan_ip}"   
   log_debug "Default gateway: $(ip route | grep default | awk '{print $3}')"
   log_debug "DNS server: $(grep nameserver /etc/resolv.conf | awk '{print $2}')"
   log_info "Loading configuration from: ${config_file}"
   source "${config_file}"  
   apple_id="$(echo -n "${apple_id}" | tr '[:upper:]' '[:lower:]')"
   apple_id_prefix="${apple_id%%@*}"
   apple_id_suffix="${apple_id##*@}"
   apple_id_domain="${apple_id_suffix%%.*}"
   apple_id_tld="${apple_id##*.}"
   apple_id_censored="${apple_id_prefix:0:1}******${apple_id_prefix:0-1}@${apple_id_domain:0:1}******.${apple_id_tld}"
   log_info " | Apple ID: ${apple_id_censored}"
   cookie_file="$(echo -n "${apple_id//[^a-z0-9_]/}")"
   cookie_file_censored="$(echo -n "${apple_id_censored//[^a-z0-9_*]/}")"
   log_info "   - Cookie path: /config/${cookie_file_censored}"
   if [ "${debug_logging}" = "true" ]
   then
      log_info " | Debug logging: Enabled"
      log_level="debug"
   else
      log_info " | Debug logging: Disabled"
      log_level="info"
   fi
   log_debug " | Running user id: $(id --user)"
   log_debug " | Running group id: $(id --group)"
   if [ "${debug_logging}" = "true" ]
   then
      log_debug " | Local user: ${user:0:2}********:${user_id}"
      log_debug " | Local group: ${group:0:2}********:${group_id}"
   else
      log_info " | Local user: ${user}:${user_id}"
      log_info " | Local group: ${group}:${group_id}"
   fi

   if [ "${icloud_china:-false}" = "true" ]
   then
      icloud_domain="icloud.com.cn"
   else
      icloud_domain="icloud.com"
   fi
   icloud_dot_com="$(nslookup -type=a ${icloud_domain} | grep -v "127.0.0.1" | grep Address | tail -1 | awk '{print $2}')"
   while [ -z "${icloud_dot_com}" ]
   do
      if [ "${dns_counter:=0}" = 0 ]
      then
         log_warning " ! Cannot find ${icloud_domain} IP address - retrying"
      fi
      sleep 10
      icloud_dot_com="$(nslookup -type=a ${icloud_domain} | grep -v "127.0.0.1" | grep Address | tail -1 | awk '{print $2}')"
      dns_counter=$((dns_counter+1))
      if [ "${dns_counter}" = 12 ]
      then
         log_error " ! Cannot find ${icloud_domain} IP address. Please check your DNS/Firewall settings - exiting"
         sleep 120
         exit 1
      fi
   done
   log_debug " | IP address for ${icloud_domain}: ${icloud_dot_com}"
   if [ "${icloud_china}" = "true" ]
   then
      if [ "${auth_china}" = "true" ]
      then
         auth_domain="cn"
      fi
   fi
   log_info " | Authentication domain: ${auth_domain:=com}"
   log_info " | Downloading from: ${icloud_domain}"
   log_info " | Cookie expiry notification period: ${notification_days}"
   log_info " | Download destination directory: ${download_path}"
   log_info " | Folder structure: ${folder_structure}"
   log_debug " | Directory permissions: ${directory_permissions}"
   log_debug " | File permissions: ${file_permissions}"
   log_info " | Keep Unicode: ${keep_unicode}"
   log_info " | Live Photo MOV Filename Policy: ${live_photo_mov_filename_policy}"
   log_info " | File Match Policy: ${file_match_policy}"
   log_info " | Download interval: ${download_interval}"
   log_info " | Download delay (minutes): ${download_delay}"
   log_info " | Set EXIF date/time: ${set_exif_datetime}"
   log_info " | Auto delete: ${auto_delete}"
   log_info " | Delete after download: ${delete_after_download}"
   if [ "${keep_icloud_recent_only}" = "true" ]
   then
      log_info " | Keep iCloud recent : Enabled"
      log_info " | Keep iCloud recent days: ${keep_icloud_recent_days}"
   fi
   log_info " | XMP sidecar: ${xmp_sidecar:-false}"
   log_info " | Delete empty directories: ${delete_empty_directories}"
   log_info " | Photo size: ${photo_size}"
   log_info " | Align RAW: ${align_raw}"
   log_info " | Single pass mode: ${single_pass}"
   if [ "${single_pass}" = "true" ]
   then
      log_debug " | Single pass mode enabled. Disabling download check"
      skip_check=true
   fi
   log_info " | Skip download check: ${skip_check}"
   if [ -n "${healthcheck_url}" ]
   then
      log_info " | Healthcheck pings: Enabled"
   fi
   log_info " | Skip live photos: ${skip_live_photos}"
   if [ -n "${recent_only}" ]
   then
      log_info " | Number of most recently added photos to download: ${recent_only}"
   else
      log_info " | Number of most recently added photos to download: Download All Photos"
   fi
   if [ -n "${photo_album}" ]
   then
      log_info " | Downloading photos from album(s): ${photo_album}"
   elif [ -n "${photo_library}" ]
   then
      log_info " | Downloading photos from library: ${photo_library}"
   else
      log_info " | Downloading photos from: Download All Photos"
   fi
   if [ -n "${until_found}" ]
   then
      log_info " | Stop downloading when prexisiting files count is: ${until_found}"
   else
      log_info " | Stop downloading when prexisiting files count is: Download All Photos"
   fi
   if [ "${skip_live_photos}" = "false" ]
   then
      log_info " | Live photo size: ${live_photo_size}"
   fi
   log_info " | Skip videos: ${skip_videos}"
   log_info " | Convert HEIC to JPEG: ${convert_heic_to_jpeg}"
   if [ "${convert_heic_to_jpeg}" = "true" ]
   then
      log_debug " | JPEG conversion quality: ${jpeg_quality}"
   fi
   if [ -n "${jpeg_path}" ]
   then
      log_info " | Converted JPEGs path: ${jpeg_path}"
   fi
   if [ "${sideways_copy_videos}" = "true" ]
   then
      log_debug " | Sideways copy videos mode: ${sideways_copy_videos_mode}"
   fi
   if [ -n "${video_path}" ]
   then
      log_info " | Sideways copied videos path: ${video_path}"
   fi
   if [ "${delete_accompanying}" = "true" ]
   then
      log_info " | Delete accompanying files (.JPG/_HEVC.MOV)"
   fi
   if [ "${fake_user_agent}" = "true" ]
   then
      log_info " | User agent impersonation for curl: Enabled"
      curl_user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36 Edge/122.0.0.0"
   else
      log_debug " | User agent impersonation for curl: Disabled"
   fi
   if [ "${nextcloud_upload}" = "true" ]
   then
      log_info " | Nextcloud upload: Enabled"
      nextcloud_url_scheme="${nextcloud_url%//*}//"
      nextcloud_url_suffix="${nextcloud_url##*//}"
      nextcloud_url_domain="${nextcloud_url_suffix%%/*}"
      nextcloud_url_tld="${nextcloud_url_domain#*.}"
      nextcloud_url_webroot="${nextcloud_url_suffix#*/}"
      nextcloud_url_censored="${nextcloud_url_domain:0:1}********.${nextcloud_url_tld}/${nextcloud_url_webroot}/${nextcloud_target_dir}/"
      nextcloud_url_censored="${nextcloud_url_censored//\/\///}"
      log_debug " | Nextcloud username: ${nextcloud_username:0:1}********${nextcloud_username:0-1}"
      log_debug " | Nextcloud target directory: ${nextcloud_target_dir}"
      log_debug " | Nextcloud destination URL: ${nextcloud_url_scheme}${nextcloud_url_censored}"
   else
      log_debug " | Nextcloud upload: Disabled"
   fi
   if [ "${synology_ignore_path}" = "true" ]
   then
      log_info " | Ignore Synology extended attribute directories: Enabled"
      ignore_path="*/@eaDir*"
   else
      log_debug " | Ignore Synology extended attribute directories: Disabled"
      ignore_path=""
   fi
   log_info "Finished loading configuration file"

   if [ -n "${notification_type}" ]
   then
      configure_notifications
   fi

   source /opt/icloudpd/bin/activate
   log_debug "Activated Python virtual environment for icloudpd"
}

log_info()
{
   echo "$(date '+%Y-%m-%d %H:%M:%S') INFO     ${1}"
}

log_info_n()
{
   echo -n "$(date '+%Y-%m-%d %H:%M:%S') INFO     ${1}... "
}

log_warning()
{
   echo "$(date '+%Y-%m-%d %H:%M:%S') WARNING  ${1}"
}

log_error()
{
   echo "$(date '+%Y-%m-%d %H:%M:%S') ERROR    ${1}"
}

log_debug()
{
   if [ "${debug_logging}" = "true" ]
   then
      echo "$(date '+%Y-%m-%d %H:%M:%S') DEBUG    ${1}"
   fi
}

run_as()
{
   if [ "$(id -u)" = 0 ]
   then
      su "${user}" -s /bin/ash -c "${1}"
   else
      /bin/ash -c "${1}"
   fi
}

sync_log_next_line()
{
   echo "$(( $(wc -l < /tmp/icloudpd/icloudpd_sync.log 2>/dev/null || echo 0) + 1 ))"
}

flag_incomplete_download()
{
   # The iCloudPD release binary exits 0 even when it fails, e.g. on "has not finished indexing yet"
   # (icloud_photos_downloader issue #1372), so a zero exit code doesn't mean the download finished.
   # A run that gets to the end always logs "All photos and videos have been downloaded" (or the
   # photos/videos variant). If this run's output, from line ${1} of the sync log, doesn't have it,
   # mark the run as failed so the usual failure handling and notification kick in.
   if [ "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" -eq 0 ] && ! tail -n +"${1}" /tmp/icloudpd/icloudpd_sync.log | grep -qE "All (photos and videos|photos|videos) have been downloaded"
   then
      echo 1 >/tmp/icloudpd/icloudpd_download_exit_code
      echo "iCloudPD exited without finishing the download. Last message: $(tail -n +"${1}" /tmp/icloudpd/icloudpd_sync.log | grep -v '^$' | tail -n 1)" >>/tmp/icloudpd/icloudpd_download_error
   fi
}

clean_notification_title()
{
   if [ -n "${notification_title}" ]
   then
      notification_title="${notification_title//[^a-zA-Z0-9_ ]/}"
      log_debug " | Cleaned notification title: ${notification_title}"
   else
      log_debug " | Notification title: ${notification_title:=boredazfcuk/iCloudPD}"
   fi
}

configure_notifications()
{
   log_info "Configuring notifications"
   notification_type_tc="$(echo ${notification_type} | cut -c 1 | tr '[:lower:]' '[:upper:]')$(echo ${notification_type} | cut -c2-)"
   if [ "${notification_type}" = "prowl" ] && [ -n "${prowl_api_key}" ]
   then
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} api key: ${prowl_api_key:0:2}********${prowl_api_key:0-2}"
      notification_url="https://api.prowlapp.com/publicapi/add"
      log_debug "   - ${notification_type_tc} notification URL: ${notification_url}"
      clean_notification_title
   elif [ "${notification_type}" = "pushover" ] && [ -n "${pushover_user}" ] && [ -n "${pushover_token}" ]
   then
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} user: ${pushover_user:0:2}********${pushover_user:0-2}"
      log_debug "   - ${notification_type_tc} token: ${pushover_token:0:2}********${pushover_token:0-2}"
      if [ -n "${pushover_sound}" ]
      then
         case "${pushover_sound}" in
            pushover|bike|bugle|cashregister|classical|cosmic|falling|gamelan|incoming|intermission|magic|mechanical|pianobar|siren|spacealarm|tugboat|alien|climb|persistent|echo|updown|vibrate|none)
               log_debug "   - ${notification_type_tc} sound: ${pushover_sound}"
            ;;
            *)
               log_debug "   - ${notification_type_tc} sound not recognised. Using default"
               unset pushover_sound
         esac
      fi
      notification_url="https://api.pushover.net/1/messages.json"
      log_debug "   - ${notification_type_tc} notification URL: ${notification_url}"
      clean_notification_title
   elif [ "${notification_type}" = "telegram" ] && [ -n "${telegram_token}" ] && [ -n "${telegram_chat_id}" ]
   then
      if [ "${telegram_http}" = "true" ]
      then
         telegram_protocol="http"
      else
         telegram_protocol="https"
      fi
      if [ -n "${telegram_server}" ]
      then
         telegram_base_url="${telegram_protocol}://${telegram_server}/bot${telegram_token}"
      else
         telegram_base_url="${telegram_protocol}://api.telegram.org/bot${telegram_token}"
      fi
      notification_url="${telegram_base_url}/sendMessage"
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} token: ${telegram_token:0:2}********${telegram_token:0-2}"
      log_debug "   - ${notification_type_tc} chat id: ${telegram_chat_id:0:2}********${telegram_chat_id:0-2}"
      log_debug "   - ${notification_type_tc} polling: ${telegram_polling}"
      log_debug "   - ${notification_type_tc} uses HTTP: ${telegram_http}"
      if [ -n "${telegram_server}" ]
      then
         log_debug "   - ${notification_type_tc} base URL: ${telegram_protocol}://${telegram_server}/bot${telegram_token:0:2}********${telegram_token:0-2}"
         log_debug "   - ${notification_type_tc} notification URL: ${telegram_protocol}://${telegram_server}y/bot${telegram_token:0:2}********${telegram_token:0-2}/sendMessage"
      else
         log_debug "   - ${notification_type_tc} base URL: ${telegram_protocol}://api.telegram.org/bot${telegram_token:0:2}********${telegram_token:0-2}"
         log_debug "   - ${notification_type_tc} notification URL: ${telegram_protocol}://api.telegram.org/bot${telegram_token:0:2}********${telegram_token:0-2}/sendMessage"
      fi
      if [ -n "${script_launch_parameters}" ]
      then
         telegram_polling="false"
      fi
      if [ "${telegram_polling}" = "true" ]
      then
         if [ "${telegram_bot_initialised}" = "true" ]
         then
            if [ -n "${telegram_server}" ]
            then
               log_debug "   - Checking ${telegram_server} for updates"
            else
               log_debug "   - Checking api.telegram.org for updates"
            fi
            telegram_update_id_offset_file="/config/telegram_update_id.num"
            if [ ! -f "${telegram_update_id_offset_file}" ]
            then
               echo -n 0 > "${telegram_update_id_offset_file}"
            fi
            telegram_update_id_offset="$(head -1 ${telegram_update_id_offset_file})"
            log_info "   - Latest update id: ${telegram_update_id_offset}"
         else
            telegram_polling=false
         fi
      fi
      log_debug "   - Silent file notifications: ${silent_file_notifications}"
      clean_notification_title
   elif [ "${notification_type}" = "openhab" ] && [ -n "${webhook_server}" ] && [ -n "${webhook_id}" ]
   then
      if [ "${webhook_https}" = "true" ]
      then
         webhook_scheme="https"
      else
         webhook_scheme="http"
      fi
      log_info " | ${notification_type_tc} notifications enabled"
      notification_url="${webhook_scheme}://${webhook_server}:${webhook_port}${webhook_path}${webhook_id}"
      log_debug "   - ${notification_type_tc} server: ${webhook_server}"
      log_debug "   - ${notification_type_tc} port: ${webhook_port:=8123}"
      log_debug "   - ${notification_type_tc} path: ${webhook_path:=/rest/items/}"
      log_debug "   - ${notification_type_tc} ID: ${webhook_id:0:2}********${webhook_id:0-2}"
      log_debug "   - ${notification_type_tc} notification URL: ${webhook_scheme}://${webhook_server}:${webhook_port}${webhook_path}${webhook_id:0:2}********${webhook_id:0-2}"
   elif [ "${notification_type}" = "webhook" ] && [ -n "${webhook_server}" ] && [ -n "${webhook_id}" ]
   then
      if [ "${webhook_https}" = "true" ]
      then
         webhook_scheme="https"
      else
         webhook_scheme="http"
      fi
      log_info " | ${notification_type_tc} notifications enabled"
      notification_url="${webhook_scheme}://${webhook_server}:${webhook_port}${webhook_path}${webhook_id}"
      log_debug "   - ${notification_type_tc} server: ${webhook_server}"
      log_debug "   - ${notification_type_tc} port: ${webhook_port:=8123}"
      log_debug "   - ${notification_type_tc} path: ${webhook_path:=/api/webhook/}"
      log_debug "   - ${notification_type_tc} ID: ${webhook_id:0:2}********${webhook_id:0-2}"
      log_debug "   - ${notification_type_tc} notification URL: ${webhook_scheme}://${webhook_server}:${webhook_port}${webhook_path}${webhook_id:0:2}********${webhook_id:0-2}"
      log_debug "   - ${notification_type_tc} body keyword: ${webhook_body:=data}"
      if [ -n "${webhook_insecure}" ] &&  [ "${debug_logging}" = "true" ]
      then
         log_debug "   - ${notification_type_tc} insecure certificates allowed"
      fi
      clean_notification_title
   elif [ "${notification_type}" = "discord" ] && [ -n "${discord_id}" ] && [ -n "${discord_token}" ]
   then
      log_info " | ${notification_type_tc} notifications enabled"
      notification_url="https://discord.com/api/webhooks/${discord_id}/${discord_token}"
      log_debug "   - ${notification_type_tc} Discord ID: ${discord_id:0:2}********${discord_id:0-2}"
      log_debug "   - ${notification_type_tc} Discord token: ${discord_token:0:2}********${discord_token:0-2}"
      log_debug "   - ${notification_type_tc} notification URL: https://discord.com/api/webhooks/${discord_id:0:2}********${discord_id:0-2}/${discord_token:0:2}********${discord_token:0-2}"
      clean_notification_title
   elif [ "${notification_type}" = "dingtalk" ] && [ -n "${dingtalk_token}" ]
   then
      notification_url="https://oapi.dingtalk.com/robot/send?access_token=${dingtalk_token}"
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} token: ${dingtalk_token:0:2}********${dingtalk_token:0-2}"
      log_debug "   - ${notification_type_tc} notification URL: https://oapi.dingtalk.com/robot/send?access_token=${dingtalk_token:0:2}********${dingtalk_token:0-2}"
   elif [ "${notification_type}" = "iyuu" ] && [ -n "${iyuu_token}" ]
   then
      notification_url="http://iyuu.cn/${iyuu_token}.send?"
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} token: ${iyuu_token}"
      log_debug "   - ${notification_type_tc} notification URL: http://iyuu.cn/${iyuu_token:0:2}********${iyuu_token:0-2}.send?"
   elif [ "${notification_type}" = "wecom" ] && [ -n "${wecom_id}" ] && [ -n "${wecom_secret}" ]
   then
      wecom_base_url="https://qyapi.weixin.qq.com"
      if [ -n "${wecom_proxy}" ]
      then
         wecom_base_url="${wecom_proxy}"
         log_debug "   - ${notification_type_tc} notifications proxy enabled : ${wecom_proxy}"
      fi
      wecom_token_url="${wecom_base_url}/cgi-bin/gettoken?corpid=${wecom_id}&corpsecret=${wecom_secret}"
      if [ "${fake_user_agent}" = "true" ]
      then
         wecom_token="$(/usr/bin/curl --silent --user-agent "${curl_user_agent}" --get "${wecom_token_url}" | awk -F\" '{print $10}')"
      else
         wecom_token="$(/usr/bin/curl --silent --get "${wecom_token_url}" | awk -F\" '{print $10}')"
      fi
      wecom_token_expiry="$(date --date='2 hour')"
      notification_url="${wecom_base_url}/cgi-bin/message/send?access_token=${wecom_token}"
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} token: ${wecom_token:0:2}********${wecom_token:0-2}"
      log_debug "   - ${notification_type_tc} token expiry time: $(date -d "${wecom_token_expiry}")"
      log_debug "   - ${notification_type_tc} notification URL: ${wecom_base_url}/cgi-bin/message/send?access_token=${wecom_token:0:2}********${wecom_token:0-2}"
   elif [ "${notification_type}" = "gotify" ] && [ -n "${gotify_app_token}" ] && [ -n "${gotify_server_url}" ]
   then
      if [ "${gotify_https}" = "true" ]
      then
         gotify_scheme="https"
      else
         gotify_scheme="http"
      fi
      log_info " | ${notification_type_tc} notifications enabled"
      notification_url="${gotify_scheme}://${gotify_server_url}/message?token=${gotify_app_token}"
      log_debug "   - ${notification_type_tc} token: ${gotify_app_token:0:2}********${gotify_app_token:0-2}"
      log_debug "   - ${notification_type_tc} server URL: ${gotify_scheme}://${gotify_server_url}"
      log_debug "   - ${notification_type_tc} notification URL: ${gotify_scheme}://${gotify_server_url}/message?token=${gotify_app_token:0:2}********${gotify_app_token:0-2}"
      clean_notification_title
   elif [ "${notification_type}" = "bark" ] && [ -n "${bark_device_key}" ] && [ -n "${bark_server}" ]
   then
      log_info " | ${notification_type_tc} notifications enabled"
      notification_url="http://${bark_server}/push"
      log_debug "   - ${notification_type_tc} device key: ${bark_device_key:0:2}********${bark_device_key:0-2}"
      log_debug "   - ${notification_type_tc} server: ${bark_server}"
      log_debug "   - ${notification_type_tc} notification URL: http://${bark_server}/push"
      clean_notification_title
   elif [ "${notification_type}" = "msmtp" ] && [ -n "${msmtp_host}" ] && [ -n "${msmtp_port}" ]
   then
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} hostname: ${msmtp_host}"
      log_debug "   - ${notification_type_tc} port number: ${msmtp_port}"
      if [ -n "${msmtp_from_name}" ]
      then
         log_debug "   - ${notification_type_tc} from name: ${msmtp_from_name}"
      fi
      if  [ -n "${msmtp_user}" ] && [ -n "${msmtp_pass}" ]
      then
         log_debug "   - ${notification_type_tc} username: ${msmtp_user}"
         log_debug "   - ${notification_type_tc} password: ${msmtp_pass:0:2}********${msmtp_pass:0-2}"
      fi
   elif [ "${notification_type}" = "signal" ] && [ -n "${signal_host}" ] && [ -n "${signal_port}" ] && [ -n "${signal_number}" ] && [ -n "${signal_recipient}" ]
   then
      log_info " | ${notification_type_tc} notifications enabled"
      log_debug "   - ${notification_type_tc} hostname: ${signal_host}"
      log_debug "   - ${notification_type_tc} port number: ${signal_port}"
      log_debug "   - ${notification_type_tc} number: ${signal_number}"
      log_debug "   - ${notification_type_tc} recipient: ${signal_recipient}"
   else
      case ${notification_type} in
         prowl|pushover|telegram|openhab|webhook|discord|dingtalk|iyuu|wecom|gotify|bark|msmtp|signal)
            log_warning " ! ${notification_type_tc} notifications enabled, but configured incorrectly - disabling notifications"
            log_warning " ! Notification type (${notification_type}) is valid, so please check other mandatory variables"
            ;;
         *)
            log_warning " ! ${notification_type} is not a valid notification type - disabling notifications."
            log_warning " ! Valid types are: <prowl|pushover|telegram|openhab|webhook|discord|dingtalk|iyuu|wecom|gotify|bark|msmtp|signal>"
            ;;
      esac
      unset notification_type prowl_api_key pushover_user pushover_token telegram_token telegram_chat_id webhook_scheme webhook_server webhook_port webhook_id dingtalk_token discord_id discord_token iyuu_token wecom_id wecom_secret gotify_app_token gotify_scheme gotify_server_url bark_device_key bark_server
   fi
   if [ "${startup_notification}" = "true" ]
   then
      log_debug " | Startup notification: Enabled"
   else
      log_debug " | Startup notification: Disabled"
   fi

   if [ "${download_notifications}" = "true" ]
   then
      log_debug " | Download notifications: Enabled"
   else
      log_debug " | Download notifications: Disabled"
      unset download_notifications
   fi
   if [ "${delete_notifications}" = "true" ]
   then
      log_debug " | Delete notifications: Enabled"
   else
      log_debug " | Delete notifications: Disabled"
      unset delete_notifications
   fi
   log_info "Configuring of notifications complete"

   if [ "${startup_notification}" = "true" ]
   then
      if [ "${icloud_china}" = "false" ]
      then
         send_notification "startup" "iCloudPD container started" "0" "iCloudPD container starting for Apple ID: ${apple_id}"
      else
         send_notification "startup" "iCloudPD container started" "0" "启动成功，开始同步当前 Apple ID 中的照片" "" "" "" "开始同步 ${name} 的 iCloud 图库" "Apple ID: ${apple_id}"
      fi
   fi
}

list_libraries()
{
   local shared_libraries
   if [ "${authentication_type}" = "MFA" ]
   then
      check_multifactor_authentication_cookie
      if [ -n "${authentication_required}" ]
      then
         log_error "Cannot continue: authentication is required. $(reauth_instructions)"
         exit 1
      fi
   else
      check_web_cookie
   fi
   IFS=$'\n'
   if [ "${skip_download}" = "false" ]
   then
      shared_libraries="$(run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --domain ${auth_domain} --directory /dev/null --list-libraries | sed '1d'")"
   fi
   log_info "Shared libraries:"
   for library in ${shared_libraries}
   do
      log_info " - ${library}"
   done
   IFS="${OLDIFS}"
}

list_albums()
{
   local photo_albums
   if [ "${authentication_type}" = "MFA" ]
   then
      check_multifactor_authentication_cookie
      if [ -n "${authentication_required}" ]
      then
         log_error "Cannot continue: authentication is required. $(reauth_instructions)"
         exit 1
      fi
   else
      check_web_cookie
   fi
   IFS=$'\n'
   if [ "${skip_download}" = "false" ]
   then
      photo_albums="$(run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --domain ${auth_domain} --directory /dev/null --list-albums | sed '1d' | sed '/^Albums:$/d'")"
   fi
   log_info "Photo albums:"
   for photo_album in ${photo_albums}
   do
      log_info " - ${photo_album}"
   done
   IFS="${OLDIFS}"
}

delete_password()
{
   if [ -f "/config/python_keyring/keyring_pass.cfg" ]
   then
      log_warning "Keyring file /config/python_keyring/keyring_pass.cfg exists, but --remove-keyring command line switch has been invoked. Removing in 30 seconds"
      if [ -z "${warnings_acknowledged}" ]
      then
         sleep 30
      else
         log_info "Warnings acknowledged, removing immediately"
      fi
      rm "/config/python_keyring/keyring_pass.cfg"
   else
      log_error "Keyring file does not exist"
   fi
}

configure_password()
{
   log_debug "Configure password"
   if [ -f "/config/python_keyring/keyring_pass.cfg" ]
   then
      if [ "$(grep -c "=" "/config/python_keyring/keyring_pass.cfg")" -eq 0 ]
      then
         log_debug "Keyring file /config/python_keyring/keyring_pass.cfg exists, but does not contain any credentials. Removing"
         rm "/config/python_keyring/keyring_pass.cfg"
      fi
   fi
   if [ ! -f "/config/python_keyring/keyring_pass.cfg" ]
   then
      if [ "${action}" = "initialise_container" ]
      then
         log_debug "Adding password to keyring file: /config/python_keyring/keyring_pass.cfg"
         run_as "/opt/icloudpd/bin/icloud --username ${apple_id} --domain ${auth_domain}"
      else
         log_error "Keyring file /config/python_keyring/keyring_pass.cfg does not exist"
         log_error " - Please add the your password to the system keyring using the --Initialise script command line option"
         log_error " - Syntax: docker exec -it <container name> sync-icloud.sh --Initialise"
         log_error " - Example: docker exec -it icloudpd sync-icloud.sh --Initialise"
         log_error "Waiting for keyring file to be created..."
         local counteraction
         counter="${counter:=0}"
         while [ ! -f "/config/python_keyring/keyring_pass.cfg" ]
         do
            sleep 5
            counter=$((counter + 1))
            if [ "${counter}" -eq 360 ]
            then
               log_error "Keyring file has not appeared within 30 minutes. Restarting container..."
               exit 1
            fi
         done
         log_debug "Keyring file exists, continuing"
      fi
   else
      log_debug "Using password stored in keyring file: /config/python_keyring/keyring_pass.cfg"
   fi
   if [ ! -f "/config/python_keyring/keyring_pass.cfg" ]
   then
      log_error "Keyring file does not exist. Please try again"
      sleep 120
      exit 1
   fi
}

generate_cookie()
{
   local mfa_options
   mfa_options=""
   if [ "${mfa_no_auto_push}" = "true" ]
   then
      mfa_options="--mfa-no-auto-push"
   fi
   if [ -f "/config/${cookie_file}" ]
   then
      mv "/config/${cookie_file}" "/config/${cookie_file}.bak"
   fi
   if [ -f "/config/${cookie_file}.session" ]
   then
      mv "/config/${cookie_file}.session" "/config/${cookie_file}session.bak"
   fi
   log_debug "Generate ${authentication_type} cookie using password stored in keyring file"
   run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --auth-only --domain ${auth_domain} ${mfa_options}"
   if [ "${authentication_type}" = "MFA" ]
   then
      if [ "$(grep -c "X-APPLE-WEBAUTH-HSA-TRUST" "/config/${cookie_file}")" -eq 1 ]
      then
         log_info "Multi-factor authentication cookie generated. Sync should now be successful"
      else
         log_error "Multi-factor authentication information missing from cookie. Authentication has failed"
         log_error " - Was the correct password entered?"
         log_error " - Was the multi-factor authentication code mistyped?"
         log_error " - Can you log into ${icloud_domain} without receiving pop-up notifications?"
         if [ "${icloud_china}" = "true" ]
         then
            log_error " - Are you based in China? You will need to set the icloud_china variable"
         fi
      fi
   else
      log_debug "Web cookie generated. Sync should now be successful"
   fi
}

check_mount()
{
   log_info "Check download directory mounted correctly..."
   if [ ! -f "${download_path}/.mounted" ]
   then
      log_warning "Failsafe file ${download_path}/.mounted file is not present. Waiting for failsafe file to be created..."
      local counter
      counter="0"
   fi
   while [ ! -f "${download_path}/.mounted" ]
   do
      sleep 5
      counter=$((counter + 1))
      if [ "${counter}" -eq 360 ]
      then
         log_error "Failsafe file has not appeared within 30 minutes. Restarting container..."
         exit 1
      fi
   done
   log_info "Failsafe file ${download_path}/.mounted exists, continuing"
}

check_keyring_exists()
{
   if [ -f "/config/python_keyring/keyring_pass.cfg" ]
   then
      log_info "Keyring file exists, continuing"
   else
      log_error "Keyring does not exist"
      log_error " - Please add your password to the system keyring by using the --Initialise script command line option"
      log_error " - Syntax: docker exec -it <container name> sync-icloud.sh --Initialise"
      log_error " - Example: docker exec -it icloudpd sync-icloud.sh --Initialise"
      log_error "Waiting for keyring file to be created..."
      local counter
      counter="${counter:=0}"
      while [ ! -f "/config/python_keyring/keyring_pass.cfg" ]
      do
         sleep 5
         counter=$((counter + 1))
         if [ "${counter}" -eq 360 ]
         then
            log_error "Keyring file has not appeared within 30 minutes. Restarting container..."
            exit 1
         fi
      done
      log_info "Keyring file exists, continuing"
   fi
}

wait_for_cookie()
{
   if [ "${1}" = "DisplayMessage" ]
   then
      log_error "Waiting for valid cookie file to be created..."
      log_error " - Please create your cookie using the --Initialise script command line option"
      log_error " - Syntax: docker exec -it <container name> sync-icloud.sh --Initialise"
      log_error " - Example: docker exec -it icloudpd sync-icloud.sh --Initialise"
   fi
   local counter
   counter="${counter:=0}"
   while [ ! -f "/config/${cookie_file}" ]
   do
      sleep 5
      counter=$((counter + 1))
      if [ "${counter}" -eq 360 ]
      then
         log_error "Valid cookie file has not appeared within 30 minutes. Restarting container..."
         exit 1
      fi
   done
}

wait_for_authentication()
{
   local counter
   counter="${counter:=0}"
   while [ "$(grep -c "X-APPLE-WEBAUTH-HSA-TRUST" "/config/${cookie_file}" >/dev/null 2>&1 && echo 1 || echo 0)" -eq 0 ]
   do
      sleep 5
      counter=$((counter + 1))
      if [ "${counter}" -eq 360 ]
      then
         log_error "Valid cookie file has not appeared within 30 minutes. Restarting container..."
         exit 1
      fi
   done
}

check_web_cookie()
{
   if [ -f "/config/${cookie_file}" ]
   then
      log_debug "Web cookie exists"
      web_cookie_expire_date="$(grep "X_APPLE_WEB_KB" "/config/${cookie_file}" | sed -e 's#.*expires="\(.*\)Z"; HttpOnly.*#\1#')"
   else
      log_error "Web cookie does not exist"
      wait_for_cookie DisplayMessage
      log_info "Cookie file exists, continuing"
   fi
}

check_multifactor_authentication_cookie()
{
   if [ -f "/config/${cookie_file}" ]
   then
      log_debug "Multi-factor authentication cookie exists"
   else
      log_error "Multi-factor authentication cookie does not exist"
      if [ "${wait_for_reauthentication}" = "true" ]
      then
         require_reauthentication "Multi-factor authentication cookie does not exist for Apple ID: ${apple_id}"
         return
      fi
      wait_for_cookie DisplayMessage
      log_debug "Multi-factor authentication cookie file exists, checking validity..."
   fi
   if [ "$(grep -c "X-APPLE-DS-WEB-SESSION-TOKEN" "/config/${cookie_file}")" -eq 1 ] && [ "$(grep -c "X-APPLE-WEBAUTH-HSA-TRUST" "/config/${cookie_file}")" -eq 0 ]
   then
      log_debug "Multi-factor authentication cookie exists, but not authenticated. Waiting for authentication to complete..."
      if [ "${wait_for_reauthentication}" = "true" ]
      then
         require_reauthentication "Multi-factor authentication has not been completed for Apple ID: ${apple_id}"
         return
      fi
      wait_for_authentication
      log_debug "Multi-factor authentication authentication complete, checking expiry date..."
   fi
   if [ "$(grep -c "X-APPLE-WEBAUTH-USER" "/config/${cookie_file}")" -eq 1 ]
   then
      mfa_expire_date="$(grep "X-APPLE-WEBAUTH-USER" "/config/${cookie_file}" | sed -e 's#.*expires="\(.*\)Z"; HttpOnly.*#\1#')"
      mfa_expire_seconds="$(date -d "${mfa_expire_date}" '+%s')"
      days_remaining="$(($((mfa_expire_seconds - $(date '+%s'))) / 86400))"
      echo "${days_remaining}" > "/config/DAYS_REMAINING"
      if [ "${days_remaining}" -gt 0 ]
      then
         valid_mfa_cookie=true
         clear_reauthentication_hold
         log_debug "Valid multi-factor authentication cookie found. Days until expiration: ${days_remaining}"
      else
         if [ "${wait_for_reauthentication}" = "true" ]
         then
            require_reauthentication "Multi-factor authentication cookie for Apple ID: ${apple_id} expired at: ${mfa_expire_date}"
            return
         fi
         rm -f "/config/${cookie_file}"
         log_error "Cookie expired at: ${mfa_expire_date}"
         log_error "Expired cookie file has been removed. Restarting container in 5 minutes"
         sleep 300
         exit 1
      fi
   else
      if [ "${wait_for_reauthentication}" = "true" ]
      then
         require_reauthentication "Cookie for Apple ID: ${apple_id} is not multi-factor authentication capable. The authentication type may have changed"
         return
      fi
      rm -f "/config/${cookie_file}"
      log_error "Cookie is not multi-factor authentication capable, authentication type may have changed"
      log_error "Invalid cookie file has been removed. Restarting container in 5 minutes"
      sleep 300
      exit 1
   fi
}

reauth_instructions()
{
   if [ "${notification_type}" = "telegram" ] && [ "${telegram_polling}" = "true" ] && [ -n "${user}" ]
   then
      if [ "${icloud_china}" = "false" ]
      then
         echo "To re-authenticate now, reply to this chat with: ${user} auth"
      else
         echo "如需立即重新验证，请在此对话中回复：${user} auth"
      fi
   else
      if [ "${icloud_china}" = "false" ]
      then
         echo "To re-authenticate now, run: docker exec -it <container name> reauth.sh"
      else
         echo "如需立即重新验证，请运行：docker exec -it <容器名称> reauth.sh"
      fi
   fi
}

require_reauthentication()
{
   local reason
   reason="${1}"
   authentication_required="${reason}"
   : "${reauth_marker_file:=/tmp/icloudpd/awaiting_reauthentication}"
   mkdir -p "$(dirname "${reauth_marker_file}")"
   printf '%s\n' "${reason}" > "${reauth_marker_file}"
   log_error "${reason}"
   log_error " - Downloads are paused. The container will stay running and remind you until re-authentication is complete"
   log_error " - $(reauth_instructions)"
}

clear_reauthentication_hold()
{
   if [ -f "${reauth_marker_file:=/tmp/icloudpd/awaiting_reauthentication}" ]
   then
      rm -f "${reauth_marker_file}"
      log_info "Re-authentication complete. Resuming synchronisation"
      if [ "${icloud_china}" = "false" ]
      then
         send_notification "startup" "iCloudPD authentication restored" "0" "Re-authentication complete for Apple ID: ${apple_id}. Synchronisation has resumed"
      else
         send_notification "startup" "iCloudPD authentication restored" "0" "${name} 的 Apple ID 重新验证成功，同步已恢复" "" "" "" "${name} 的 iCloud 图库同步已恢复" "Apple ID: ${apple_id}"
      fi
   fi
   unset authentication_required next_reauth_notification_time
}

reauthentication_reminder()
{
   local reminder_interval reminder_message
   reminder_interval="${reauth_notification_interval:-${download_interval}}"
   if [ "${icloud_china}" = "false" ]
   then
      reminder_message="Authentication required for Apple ID: ${apple_id} - ${authentication_required}. Downloads are paused until this is resolved. $(reauth_instructions)"
   else
      reminder_message="${name} 的 Apple ID 需要重新验证 - ${authentication_required}。下载已暂停。$(reauth_instructions)"
   fi
   log_warning "${reminder_message}"
   if [ "$(date +%s)" -ge "${next_reauth_notification_time:=0}" ]
   then
      if [ "${icloud_china}" = "false" ]
      then
         send_notification "cookie expired" "iCloudPD authentication required" "1" "${reminder_message}"
      else
         send_notification "cookie expired" "iCloudPD authentication required" "1" "${reminder_message}" "" "" "" "${name} 的 iCloud 需要重新验证" "${reminder_message}"
      fi
      next_reauth_notification_time="$(date +%s -d "+${reminder_interval} seconds")"
      log_debug "Next re-authentication reminder not before: $(date +%c -d "@${next_reauth_notification_time}")"
   fi
}

display_multifactor_authentication_expiry()
{
   local error_message reauth_message
   log_info "Multi-factor authentication cookie expires: ${mfa_expire_date/ / @ }"
   log_info "Days remaining until expiration: ${days_remaining}"
   if [ "${days_remaining}" -le "${notification_days}" ]
   then
      reauth_message="$(reauth_instructions)"
      if [ "${days_remaining}" -eq 1 ]
      then
         cookie_status="cookie expired"
         if [ "${icloud_china}" = "false" ]
         then
            error_message="Final day before multi-factor authentication cookie expires for Apple ID: ${apple_id} - Please reinitialise now. This is your last reminder. ${reauth_message}"
         else
            error_message="今天是 ${name} 的 Apple ID 两步验证 cookie 到期前的最后一天 - 请立即重新初始化，这是最后的提醒。${reauth_message}"
         fi
      else
         cookie_status="cookie expiration"
         if [ "${icloud_china}" = "false" ]
         then
            error_message="Only ${days_remaining} days until multi-factor authentication cookie expires for Apple ID: ${apple_id} - Please reinitialise. ${reauth_message}"
         else
            error_message="${days_remaining} 天后 ${name} 的 Apple ID 两步验证将到期 - 请立即重新初始化。${reauth_message}"
         fi
      fi
      log_warning "${error_message}"
      if [ "${download_time:=$(date +%s -d '+15 minutes')}" -gt "${next_notification_time:=$(date +%s)}" ]
      then
         if [ "${icloud_china}" = "false" ]
         then
            send_notification "${cookie_status}" "Multi-factor Authentication Cookie Expiration" "2" "${error_message}"
         else
            send_notification "${cookie_status}" "Multi-factor Authentication Cookie Expiration" "2" "${error_message}" "" "" "" "${days_remaining} 天后，${name} 的身份验证到期" "${error_message}"
         fi
         next_notification_time="$(date +%s -d "+24 hour")"
         log_debug "Next notification not before: $(date +%H:%M:%S -d "${next_notification_time} seconds")"
      fi
   fi
}

check_files()
{
   if [ -f "/tmp/icloudpd/icloudpd_check.log" ]
   then
      rm "/tmp/icloudpd/icloudpd_check.log"
   fi
   log_info "Check for new files using password stored in keyring file"
   log_info "Generating list of files in iCloud. This may take a long time if you have a large photo collection. Please be patient. Nothing is being downloaded at this time"
   >/tmp/icloudpd/icloudpd_check_error
   if [ -n "${photo_album}" ] && [ "${photo_album}" != "all albums" ] && [ -n "${photo_library}" ]
   then
      local libraries_to_check album_arg
      libraries_to_check="$(resolve_library_list)"
      check_exit_code=0
      local any_library_succeeded=false
      IFS=","
      for album_arg in ${photo_album}
      do
         for library in ${libraries_to_check}
         do
            log_debug "Checking album '${album_arg}' in library: ${library}"
            log_debug "Launch command: /opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames --library ${library} --album ${album_arg}"
            >/tmp/icloudpd/icloudpd_check_error_tmp
            run_as "(/opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames --library \"${library}\" --album \"${album_arg}\" 2>/tmp/icloudpd/icloudpd_check_error_tmp; echo \$? >/tmp/icloudpd/icloudpd_check_exit_code) | tee -a /tmp/icloudpd/icloudpd_check.log"
            if grep -q "KeyError" /tmp/icloudpd/icloudpd_check_error_tmp 2>/dev/null
            then
               log_debug "Album '${album_arg}' not found in library '${library}', skipping"
            elif [ -s /tmp/icloudpd/icloudpd_check_error_tmp ]
            then
               cat /tmp/icloudpd/icloudpd_check_error_tmp >> /tmp/icloudpd/icloudpd_check_error
               check_exit_code=1
            else
               any_library_succeeded=true
            fi
         done
      done
      IFS="${OLDIFS}"
      if [ "${any_library_succeeded}" = "false" ] && [ "${check_exit_code}" -eq 0 ]
      then
         check_exit_code=1
         echo "Album(s) not found in any library" >> /tmp/icloudpd/icloudpd_check_error
      fi
   elif [ -n "${photo_library}" ]
   then
      local libraries_to_check
      libraries_to_check="$(resolve_library_list)"
      check_exit_code=0
      IFS=","
      for library in ${libraries_to_check}
      do
         log_debug "Checking library: ${library}"
         log_debug "Launch command: /opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames --library ${library}"
         run_as "(/opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames --library \"${library}\" 2>>/tmp/icloudpd/icloudpd_check_error; echo \$? >/tmp/icloudpd/icloudpd_check_exit_code) | tee -a /tmp/icloudpd/icloudpd_check.log"
         local library_exit_code
         library_exit_code="$(cat /tmp/icloudpd/icloudpd_check_exit_code)"
         if [ "${library_exit_code}" -ne 0 ]
         then
            check_exit_code="${library_exit_code}"
         fi
      done
      IFS="${OLDIFS}"
   elif [ -n "${photo_album}" ] && [ "${photo_album}" != "all albums" ]
   then
      log_debug "Launch command: /opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames --album ${photo_album}"
      run_as "(/opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames --album \"${photo_album}\" 2>/tmp/icloudpd/icloudpd_check_error; echo \$? >/tmp/icloudpd/icloudpd_check_exit_code) | tee /tmp/icloudpd/icloudpd_check.log"
      check_exit_code="$(cat /tmp/icloudpd/icloudpd_check_exit_code)"
   else
      log_debug "Launch command: /opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames"
      run_as "(/opt/icloudpd/bin/icloudpd --directory ${download_path} --cookie-directory /config --username ${apple_id} --domain ${auth_domain} --folder-structure ${folder_structure} --keep-unicode-in-filenames --only-print-filenames 2>/tmp/icloudpd/icloudpd_check_error; echo \$? >/tmp/icloudpd/icloudpd_check_exit_code) | tee /tmp/icloudpd/icloudpd_check.log"
      check_exit_code="$(cat /tmp/icloudpd/icloudpd_check_exit_code)"
   fi
   if [ "${check_exit_code}" -ne 0 ] || [ -s /tmp/icloudpd/icloudpd_check_error ]
   then
      log_error "Failed check for new files files"
      check_failed=true
      log_error " - Can you log into ${icloud_domain} without receiving pop-up notifications?"
      log_error "Error debugging info:"
      log_error "$(cat /tmp/icloudpd/icloudpd_check_error)"
      if [ "${debug_logging}" != "true" ]
      then
         log_error "Please set debug_logging=true in your icloudpd.conf file then reproduce the error"
         log_error "***** Once you have captured this log file, please post it along with a description of your problem, here: https://github.com/boredazfcuk/docker-icloudpd/issues *****"
      else
         log_error "***** Please post the above debug log, along with a description of your problem, here: https://github.com/boredazfcuk/docker-icloudpd/issues *****"
      fi
      if [ "${icloud_china}" = "false" ]
      then
         send_notification "failure" "iCloudPD container failure" "1" "iCloudPD failed check for new files for Apple ID: ${apple_id}"
      else
         syn_end_time="$(date '+%H:%M:%S')"
         syn_next_time="$(date +%H:%M:%S -d "${download_interval} seconds")"
         send_notification "failure" "iCloudPD container failure" "1" "检查 iCloud 图库新照片失败，将在 ${syn_next_time} 再次尝试" "" "" "" "检查 ${name} 的 iCloud 图库新照片失败" "将在 ${syn_next_time} 再次尝试"
      fi
   else
      log_info "Check successful"
      check_files_count="$(wc --lines /tmp/icloudpd/icloudpd_check.log | awk '{print $1}')"
      if [ "${check_files_count}" -gt 0 ]
      then
         log_info "New files detected: ${check_files_count}"
      else
         log_info "No new files detected. Nothing to download"
      fi
   fi
   login_counter=$((login_counter + 1))
}

downloaded_files_notification()
{
   IFS=$'\n'
   local new_files_count new_files_preview new_files_text
   new_files="$(grep "Downloaded /" /tmp/icloudpd/icloudpd_sync.log)"
   new_files_count="$(grep -c "Downloaded /" /tmp/icloudpd/icloudpd_sync.log)"
   if [ "${new_files_count:=0}" -gt 0 ]
   then
      log_info "New files downloaded: ${new_files_count}"
      new_files_preview="$(echo "${new_files}" | cut --delimiter " " --fields 9- | sed -e "s%${download_path}/%%g" | head -10)"
      new_files_preview_count="$(echo "${new_files_preview}" | wc -l)"
      if [ "${icloud_china}" = "false" ]
      then
         new_files_text="Files downloaded for Apple ID ${apple_id}: ${new_files_count}"
         if [ "${silent_file_notifications}" = "true" ]
         then
            disable_notification=true
         fi
         send_notification "downloaded files" "New files detected" "0" "${new_files_text}" "${new_files_preview_count}" "downloaded" "${new_files_preview}"
      else
         # 结束时间、下次同步时间
         syn_end_time="$(date '+%H:%M:%S')"
         syn_next_time="$(date +%H:%M:%S -d "${download_interval} seconds")"
         new_files_text="iCloud 图库同步完成，新增 ${new_files_count} 张照片"
         send_notification "downloaded files" "New files detected" "0" "${new_files_text}" "${new_files_preview_count}" "下载" "${new_files_preview}" "新增 ${new_files_count} 张照片 - ${name}" "下次同步时间 ${syn_next_time}"
      fi
   fi
   IFS="${OLDIFS}"
}

deleted_files_notification()
{
   IFS=$'\n'
   local deleted_files deleted_files_count deleted_files_preview deleted_files_text
   deleted_files="$(grep "Deleted /" /tmp/icloudpd/icloudpd_sync.log)"
   deleted_files_count="$(grep -c "Deleted /" /tmp/icloudpd/icloudpd_sync.log)"
   if [ "${deleted_files_count:=0}" -gt 0 ]
   then
      log_info "Number of files deleted: ${deleted_files_count}"
      deleted_files_preview="$(echo "${deleted_files}" | cut --delimiter " " --fields 9- | sed -e "s%${download_path}/%%g" -e "s%!$%%g" | tail -10)"
      deleted_files_preview_count="$(echo "${deleted_files_preview}" | wc -l)"
      if [ "${icloud_china}" = "false" ]
      then
         deleted_files_text="Files deleted for Apple ID ${apple_id}: ${deleted_files_count}"
         if [ "${silent_file_notifications}" = "true" ]
         then
            disable_notification=true
         fi
         send_notification "deleted files" "Recently deleted files detected" "0" "${deleted_files_text}" "${deleted_files_preview_count}" "deleted" "${deleted_files_preview}"
      else
         # 结束时间、下次同步时间
         syn_end_time="$(date '+%H:%M:%S')"
         syn_next_time="$(date +%H:%M:%S -d "${download_interval} seconds")"
         deleted_files_text="iCloud 图库同步完成，删除 ${deleted_files_count} 张照片"
         send_notification "deleted files" "Recently deleted files detected" "0" "${deleted_files_text}" "${deleted_files_preview_count}" "删除" "${deleted_files_preview}" "删除 ${deleted_files_count} 张照片 - ${name}" "下次同步时间 ${syn_next_time}"
      fi
   fi
   IFS="${OLDIFS}"
}

resolve_library_list()
{
   local all_libraries resolved_list
   if [ "${photo_library}" = "all libraries" ]
   then
      log_debug "Fetching libraries list..." >&2
      all_libraries="$(run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --domain ${auth_domain} --directory /dev/null --list-libraries" | sed '/^[0-9]/d' | sed '/^Libraries:$/d')"
      log_debug "Building list of libraries..." >&2
      IFS=$'\n'
      for library in ${all_libraries}
      do
         if [ -n "${skip_library}" ] && [ "${skip_library}" = "${library}" ]
         then
            continue
         fi
         log_debug " - ${library}" >&2
         if [ -z "${resolved_list}" ]
         then
            resolved_list="${library}"
         else
            resolved_list="${resolved_list},${library}"
         fi
      done
      IFS="${OLDIFS}"
   else
      resolved_list="${photo_library}"
   fi
   echo "${resolved_list}"
}

download_albums()
{
   local all_albums albums_to_download
   if [ "${photo_album}" = "all albums" ]
   then
      all_albums="$(run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --domain ${auth_domain} --directory /dev/null --list-albums | sed '1d' | sed '/^Albums:$/d'")"
      log_debug "Buildling list of albums to download..."
      IFS=$'\n'
      for album in ${all_albums}
      do
         if [ -n "${skip_album}" ]
         then
            if [ ! "${skip_album}" = "${album}" ]
            then
               log_debug " - ${album}"
               if [ -z "${albums_to_download}" ]
               then
                  albums_to_download="${album}"
               else
                  albums_to_download="${albums_to_download},${album}"
               fi
            fi
         else
            log_debug " - ${album}"
            if [ -z "${albums_to_download}" ]
            then
               albums_to_download="${album}"
            else
               albums_to_download="${albums_to_download},${album}"
            fi
         fi
      done
   else
      albums_to_download="${photo_album}"
   fi
   IFS=","
   log_debug "Starting albums download..."
   # Clear log file for the download list to append to
   echo "" > /tmp/icloudpd/icloudpd_sync.log
   local libraries_to_download sync_log_start
   if [ -n "${photo_library}" ]
   then
      libraries_to_download="$(resolve_library_list)"
   fi
   for album in ${albums_to_download}
   do
      log_info "Downloading album: ${album}"
      if [ -n "${photo_library}" ]
      then
         local album_found download_failed
         album_found=false
         download_failed=false
         IFS=","
         for library in ${libraries_to_download}
         do
            log_info "Downloading album '${album}' from library: ${library}"
            sync_log_start="$(sync_log_next_line)"
            if [ "${albums_with_dates}" = "true" ]
            then
               log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${library}/${album}/${folder_structure}\" --album \"${album}\" --library \"${library}\" 2>/tmp/icloudpd/icloudpd_download_error"
               run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${library}/${album}/${folder_structure}\" --album \"${album}\" --library \"${library}\" 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee -a /tmp/icloudpd/icloudpd_sync.log"
            else
               log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${library}/${album}\" --album \"${album}\" --library \"${library}\" 2>/tmp/icloudpd/icloudpd_download_error"
               run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${library}/${album}\" --album \"${album}\" --library \"${library}\" 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee -a /tmp/icloudpd/icloudpd_sync.log"
            fi
            flag_incomplete_download "${sync_log_start}"
            if grep -q "KeyError" /tmp/icloudpd/icloudpd_download_error 2>/dev/null
            then
               log_debug "Album '${album}' not found in library '${library}', skipping"
               continue
            elif [ -s /tmp/icloudpd/icloudpd_download_error ]
            then
               log_error "Failed downloading album '${album}' from library: ${library}"
               download_failed=true
               break
            else
               album_found=true
            fi
         done
         if [ "${download_failed}" = "true" ]
         then
            IFS="${OLDIFS}"
            sleep 10
            break
         fi
         if [ "${album_found}" = "false" ]
         then
            log_error "Album '${album}' not found in any library"
            echo 1 > /tmp/icloudpd/icloudpd_download_exit_code
            echo "Album '${album}' not found in any library" > /tmp/icloudpd/icloudpd_download_error
            IFS="${OLDIFS}"
            sleep 10
            break
         fi
         # Album downloaded from at least one library — mark success
         echo 0 > /tmp/icloudpd/icloudpd_download_exit_code
         >/tmp/icloudpd/icloudpd_download_error
      else
         sync_log_start="$(sync_log_next_line)"
         if [ "${albums_with_dates}" = "true" ]
         then
            log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${album}/${folder_structure}\" --album \"${album}\" 2>/tmp/icloudpd/icloudpd_download_error"
            run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${album}/${folder_structure}\" --album \"${album}\" 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee -a /tmp/icloudpd/icloudpd_sync.log"
         else
            log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${album}\" --album \"${album}\" 2>/tmp/icloudpd/icloudpd_download_error"
            run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure \"${album}\" --album \"${album}\" 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee -a /tmp/icloudpd/icloudpd_sync.log"
         fi
         flag_incomplete_download "${sync_log_start}"
         if [ "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" -ne 0 ]
         then
            log_error "Failed downloading album: ${album}"
            IFS="${OLDIFS}"
            sleep 10
            break
         fi
      fi
   done
   IFS="${OLDIFS}"
}

download_libraries()
{
   local libraries_to_download sync_log_start
   libraries_to_download="$(resolve_library_list)"
   # Clear log file for the download list to append to
   echo -n "" > /tmp/icloudpd/icloudpd_sync.log
   IFS=","
   for library in ${libraries_to_download}
   do
      log_info "Downloading library: ${library}"
      sync_log_start="$(sync_log_next_line)"
      if [ "${libraries_with_dates}" = "true" ]
      then
         log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure ${library}/${folder_structure} --library ${library} 2>/tmp/icloudpd/icloudpd_download_error"
         run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level "${log_level}" --folder-structure "${library}/${folder_structure}" --library "${library}" 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee -a /tmp/icloudpd/icloudpd_sync.log"
      else
         log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} --folder-structure ${library} --library ${library} 2>/tmp/icloudpd/icloudpd_download_error"
         run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level "${log_level}" --folder-structure "${library}" --library "${library}" 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee -a /tmp/icloudpd/icloudpd_sync.log"
      fi
      flag_incomplete_download "${sync_log_start}"
      if [ "$(cat /tmp/icloudpd/icloudpd_download_exit_code)" -ne 0 ]
      then
         log_error "Failed downloading library: ${library}"
         IFS="${OLDIFS}"
         sleep 10
         break
      fi
   done
   IFS="${OLDIFS}"
}

download_photos()
{
   log_debug "iCloudPD launch command: /opt/icloudpd/bin/icloudpd --log-level ${log_level} ${command_line} 2>/tmp/icloudpd/icloudpd_download_error"
   if [ "${skip_download}" = "false" ]
   then
      run_as "(/opt/icloudpd/bin/icloudpd ${command_line} --log-level ${log_level} 2>/tmp/icloudpd/icloudpd_download_error; echo \$? >/tmp/icloudpd/icloudpd_download_exit_code) | tee /tmp/icloudpd/icloudpd_sync.log"
      flag_incomplete_download 1
   else
      log_debug "Skip download: ${skip_download} - skipping"
      echo 0 >/tmp/icloudpd/icloudpd_download_exit_code
      touch /tmp/icloudpd/icloudpd_sync.log
   fi
}

check_nextcloud_connectivity()
{
   local nextcloud_check_result counter
   log_info "Checking Nextcloud connectivity..."
   nextcloud_check_result="$(curl --silent --max-time 15 --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --output /dev/null "${nextcloud_url}/remote.php/dav/files/${nextcloud_username}/")"
   if [ "${nextcloud_check_result}" -ne 200 ]
   then
      log_error "Nextcloud connectivity check failed: ${nextcloud_check_result}"
      fail_time="$(date "+%a %d %B %H:%M:%S (%Z) %Y")"
      send_notification "Nextcloud" "failed" "0" "Nextcloud connectivity check failed for user: ${user}. Waiting for server to come back online..."
      while [ "${nextcloud_check_result}" -ne 200 ]
      do
         sleep 45
         counter=$((counter + 1))
         if [ "${counter}" -eq 15 ] || [ "${counter}" -eq 60 ] || [ "${counter}" -eq 300 ]
         then
            send_notification "Nextcloud" "failed" "0" "Nextcloud has been offline for user ${user} since ${fail_time}. Please take corrective action. icloudpd will remain paused until this issue is rectified"
         fi
         nextcloud_check_result="$(curl --silent --location --max-time 15 --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --output /dev/null "${nextcloud_url}/remote.php/dav/files/${nextcloud_username}/")"
      done
      send_notification "Nextcloud" "success" "0" "Nextcloud server is back online. Resuming operation"
   fi
}

nextcloud_url_encoder()
{
   echo "$@" | sed \
      -e 's/%/%25/g' \
      -e 's/ /%20/g' \
      -e 's/!/%21/g' \
      -e 's/"/%22/g' \
      -e "s/'/%27/g" \
      -e 's/#/%23/g' \
      -e 's/(/%28/g' \
      -e 's/)/%29/g' \
      -e 's/+/%2b/g' \
      -e 's/,/%2c/g' \
      -e 's/:/%3a/g' \
      -e 's/;/%3b/g' \
      -e 's/?/%3f/g' \
      -e 's/@/%40/g' \
      -e 's/\$/%24/g' \
      -e 's/\&/%26/g' \
      -e 's/\*/%2a/g' \
      -e 's/\[/%5b/g' \
      -e 's/\\/%5c/g' \
      -e 's/\]/%5d/g' \
      -e 's/\^/%5e/g' \
      -e 's/`/%60/g' \
      -e 's/{/%7b/g' \
      -e 's/|/%7c/g' \
      -e 's/}/%7d/g' \
      -e 's/~/%7e/g'
}

nextlcoud_create_directories()
{
   IFS=$'\n'
   local destination_directories encoded_destination_directories curl_response
   log_info "Checking Nextcloud destination directories..."
   destination_directories=$(grep "Downloaded /" /tmp/icloudpd/icloudpd_sync.log | cut --delimiter " " --fields 9- | sed "s%${download_path}%%" | while read -r line
      do
         for level in $(seq 1 $(echo "${line}" | tr -cd '/' | wc -c))
         do
            echo "${line}" | cut -d'/' -f1-"${level}"
         done
      done | sort --unique)

   encoded_destination_directories=$(for destination_directory in $destination_directories
      do
         echo "${nextcloud_url}/remote.php/dav/files/$(echo $(nextcloud_url_encoder "${nextcloud_username}/${nextcloud_target_dir}${destination_directory}/"))"
      done)
   IFS="${OLDIFS}"

   for nextcloud_destination in ${encoded_destination_directories}; do
      log_info_n " - ${nextcloud_destination} "
      curl_response="$(curl --silent --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --output /dev/null "${nextcloud_destination}")"
      if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
      then
         echo "Exists"
      else
         echo "Missing"
         log_info_n "Creating Nextcloud directory: ${nextcloud_destination} "
         curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --request MKCOL "${nextcloud_destination}")"
         if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
         then
            echo "Success"
         else
            echo "Error: ${curl_response}"
         fi
      fi
   done
}

nextcloud_sync()
{
   local new_files_count deleted_files_count

   new_files_count="$(grep -c "Downloaded /" /tmp/icloudpd/icloudpd_sync.log)"
   deleted_files_count="$(grep -c "Deleted /" /tmp/icloudpd/icloudpd_sync.log)"

   if [ "${new_files_count:=0}" -gt 0 ]
   then
      check_nextcloud_connectivity
      nextlcoud_create_directories
      nextcloud_upload
   fi

   if [ "${deleted_files_count:=0}" -gt 0 ]
   then
      if [ "${nextcloud_delete}" = "true" ]
      then
         check_nextcloud_connectivity
         nextcloud_delete
         nextlcoud_delete_directories
      fi
   fi
}

nextcloud_upload()
{
   IFS=$'\n'
   local relative_filename nextcloud_destination curl_response
   log_info "Uploading files to Nextcloud"
   for full_filename in $(grep "Downloaded /" /tmp/icloudpd/icloudpd_sync.log | cut --delimiter " " --fields 9-)
   do
      relative_filename="$(echo ${full_filename} | sed "s%${download_path}%%")"
      nextcloud_destination="${nextcloud_url}/remote.php/dav/files/$(nextcloud_url_encoder "${nextcloud_username}/${nextcloud_target_dir}${relative_filename}")"
      if [ ! -f "${full_filename}" ]
      then
         log_warning "Media file ${full_filename} does not exist. It may exist in 'Recently Deleted' so has been removed post download"
      else
         log_info_n "Uploading ${full_filename} to ${nextcloud_destination}"
         curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --upload-file "${full_filename}" "${nextcloud_destination}")"
         if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
         then
            echo "Success"
         else
            echo "Unexpected response: ${curl_response}"
         fi
         if [ "${full_filename##*.}" = 'HEIC' ]
         then
            file_extension='JPG'
         elif [ "${full_filename##*.}" = 'heic' ]
         then
            file_extension='jpg'
         fi
         if [ -f "${full_filename%.*}.${file_extension}" ]
         then
            log_info_n "Uploading ${full_filename} to ${nextcloud_destination%.*}.${file_extension}"
            curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --upload-file "${full_filename}" "${nextcloud_destination%.*}.${file_extension}")"
            if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
            then
               echo "Success"
            else
               echo "Unexpected response: ${curl_response}"
            fi
         fi
      fi
   done
   IFS="${OLDIFS}"
}

nextcloud_delete()
{
   IFS=$'\n'
   local relative_filename nextcloud_destination curl_response
   log_info "Delete files from Nextcloud..."
   for full_filename in $(grep "Deleted /" /tmp/icloudpd/icloudpd_sync.log | cut --delimiter " " --fields 9-)
   do
      relative_filename="$(echo ${full_filename} | sed "s%${download_path}%%")"
      nextcloud_destination="${nextcloud_url}/remote.php/dav/files/$(nextcloud_url_encoder "${nextcloud_username}/${nextcloud_target_dir}${relative_filename}")"
      log_debug "Checking file path: ${nextcloud_destination}"
      curl_response="$(curl --silent --show-error --location --head --user "${nextcloud_username}:${nextcloud_password}" "${nextcloud_destination}" --output /dev/null --write-out "%{http_code}")"
      if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 200 ]
      then
         log_info_n " - File exists, deleting"
         if curl --silent --show-error --location --request DELETE --user "${nextcloud_username}:${nextcloud_password}" --output /dev/null "${nextcloud_destination}"
         then
            echo "Success"
         else
            echo "Error: $?"
         fi
      elif [ "${curl_response}" -eq 404 ]
      then
         echo "File not found: ${nextcloud_destination}"
      else
         echo "Unexpected response: ${curl_response}"
      fi
      if [ "${full_filename##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      elif [ "${full_filename##*.}" = 'heic' ]
      then
         file_extension='jpg'
      fi
      if [ -f "${full_filename%.*}.${file_extension}" ]
      then
         log_debug "Checking file path: ${nextcloud_destination%.*}.${file_extension}"
         curl_response="$(curl --silent --show-error --location --head --user "${nextcloud_username}:${nextcloud_password}" "${nextcloud_destination%.*}.${file_extension}" --output /dev/null --write-out "%{http_code}")"
         if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 200 ]
         then
            log_info_n " - File exists, deleting"
            if curl --silent --show-error --location --request DELETE --user "${nextcloud_username}:${nextcloud_password}" --output /dev/null "${nextcloud_destination%.*}.${file_extension}"
            then
               echo "Success"
            else
               echo "Error: $?"
            fi
         elif [ "${curl_response}" -eq 404 ]
         then
            echo "File not found: ${nextcloud_destination%.*}.${file_extension}"
         else
            echo "Unexpected response: ${curl_response}"
         fi
      fi
   done
   IFS="${OLDIFS}"
}

nextlcoud_delete_directories()
{
   IFS=$'\n'
   local directories_list nextcloud_target curl_response
   log_info "Checking for empty Nextcloud destination directories to remove..."
   directories_list="$(grep "Deleted /" /tmp/icloudpd/icloudpd_sync.log | cut --delimiter " " --fields 9- | sed 's~\(.*/\).*~\1~' | sed "s%${download_path}%%" | sort --unique --reverse | grep -v "^$")"
   for target_directory in ${directories_list}
   do
      nextcloud_target="${nextcloud_url}/remote.php/dav/files/$(nextcloud_url_encoder "${nextcloud_username}/${nextcloud_target_dir}${target_directory}")"
      log_debug "Checking if Nextcloud directory is empty: ${nextcloud_target}"
      curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --request PROPFIND "${nextcloud_target}" | grep -ow '<d:href>' | wc -l)"
      if [ "${curl_response}" -ge 2 ]
      then
         log_debug " - Not removing directory as it contains items: $((curl_response -1 ))"
      else
         log_info_n " - Removing empty Nextcloud directory: ${nextcloud_target}"
         curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --output /dev/null --request DELETE "${nextcloud_target}")"
         if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
         then
            echo "Success"
         else
            echo "Unexpected response: ${curl_response}"
         fi
      fi
   done
   IFS="${OLDIFS}"
}

nextcloud_upload_library()
{
   log_info "Uploading entire library to Nextcloud. This may take a while..."
   local destination_directories encoded_destination_directories relative_filename nextcloud_destination curl_response
   log_info "Checking Nextcloud destination directories..."
   destination_directories=$(find "${download_path}" -type d ! -name '.*' 2>/dev/null | sed "s%${download_path}%%" | grep -v "^$" | sort --unique)

   IFS=$'\n'
   encoded_destination_directories=$(for destination_directory in $destination_directories
      do
         echo "${nextcloud_url}/remote.php/dav/files/$(echo $(nextcloud_url_encoder "${nextcloud_username}/${nextcloud_target_dir}${destination_directory}"))"
      done)
   IFS="${OLDIFS}"

   for nextcloud_destination in ${encoded_destination_directories}; do
      log_info_n " - ${nextcloud_destination} "
      curl_response="$(curl --silent --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --output /dev/null "${nextcloud_destination}")"
      if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
      then
         echo "Exists"
      else
         echo "Missing"
         log_info_n "Creating Nextcloud directory: ${nextcloud_destination} "
         curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --request MKCOL "${nextcloud_destination}")"
         if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
         then
            echo "Success"
         else
            echo "Error: ${curl_response}"
         fi
      fi
   done

   log_info "Checking Nextcloud destination files..."
   IFS=$'\n'
   for full_filename in $(find "${download_path}" -type f ! -name '.*' 2>/dev/null)
   do
      relative_filename="$(echo ${full_filename} | sed "s%${download_path}%%")"
      nextcloud_destination="${nextcloud_url}/remote.php/dav/files/$(nextcloud_url_encoder "${nextcloud_username}/${nextcloud_target_dir}${relative_filename}")"

      log_info_n "Uploading ${full_filename} to ${nextcloud_destination}"
      if curl --silent --output /dev/null --fail --head --user "${nextcloud_username}:${nextcloud_password}" "${nextcloud_destination}"
      then
         echo "File already exists"
      else
         curl_response="$(curl --silent --show-error --location --user "${nextcloud_username}:${nextcloud_password}" --write-out "%{http_code}" --upload-file "${full_filename}" "${nextcloud_destination}")"
         if [ "${curl_response}" -ge 200 ] && [ "${curl_response}" -le 299 ]
         then
            echo "Success"
         else
            echo "Unexpected response: ${curl_response}"
         fi
      fi

   done
   IFS="${OLDIFS}"
}

convert_downloaded_heic_to_jpeg()
{
   IFS=$'\n'
   log_info "Convert HEIC to JPEG..."
   for heic_file in $(grep "Downloaded /" /tmp/icloudpd/icloudpd_sync.log | grep -i ".HEIC" | cut --delimiter " " --fields 9-)
   do
      if [ ! -f "${heic_file}" ]
      then
         log_warning "HEIC file ${heic_file} does not exist. It may exist in 'Recently Deleted' so has been removed post download"
      else
         if [ "${heic_file##*.}" = 'HEIC' ]
         then
            file_extension='JPG'
         else
            file_extension='jpg'
         fi
         jpeg_file="${heic_file%.*}.${file_extension}"
         if [ -n "${jpeg_path}" ]
         then
            jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
            jpeg_directory="$(dirname "${jpeg_file}")"
            if [ ! -d "${jpeg_directory}" ]
            then
               mkdir --parents "${jpeg_directory}"
               chown "${user}:${group}" "${jpeg_directory}"
            fi
         fi
         log_info "Converting ${heic_file} to ${jpeg_file}"
         magick -quality "${jpeg_quality}" "${heic_file}" "${jpeg_file}"
         heic_date="$(date -r "${heic_file}" +"%a %b %e %T %Y")"
         log_debug "Timestamp of HEIC file: ${heic_date}"
         touch --reference="${heic_file}" "${jpeg_file}"
         log_debug "Setting timestamp of ${jpeg_file} to ${heic_date}"
         log_debug "Correct owner and group of ${jpeg_file} to ${user}:${group}"
         chown "${user}:${group}" "${jpeg_file}"
      fi
   done
   IFS="${OLDIFS}"
}

sideways_copy_all_videos()
{
   # Copy videos sideways to alternate directory
   local video_list sorted_video_list
   log_info "Sideways copy all videos to alternate directory..."
   if [ -z "${video_path}" ] 
   then
      log_error "Video path is not configured. Cannot sideways copy all videos. Exiting."
      sleep 120
      exit 1
   elif [ ! -d "${video_path}" ]
   then
      log_error "Video path configured does not exit: ${video_path}. Cannot sideways copy all videos. Exiting"
      sleep 120
      exit 1
   fi

   IFS=$'\n'
   video_list="$(find "${download_path}" -type f -iname "*.mp4" -o -iname "*.mov" | grep -vi hevc.mov)"
   sorted_video_list="$(for line in ${video_list}; do echo ${line}; done | sort --unique)"
   destination_directories=$(echo "${sorted_video_list}" | while read -r line
   do
      for level in $(seq 1 $(echo "${line}" | tr -cd '/' | wc -c))
      do
         echo "${line}" | cut --delimiter'/'--fields 1-"${level}"
      done
   done | sort --unique)

   log_debug " - Creating destination folders..."
   for folder in ${destination_directories}
   do
      log_debug "   | Processing: ${video_path}/${folder}"
      if [ ! -d "${video_path}/${folder}" ]
      then
         log_debug "   | Creating: ${video_path}/${folder}"
         mkdir --parents "${video_path}/${folder}" >/dev/null
         chown --reference="${folder}" "${video_path}/${folder}"
         chmod --reference="${folder}" "${video_path}/${folder}"
      fi
   done

   log_debug " - Sideways copying all videos with copy mode: ${sideways_copy_videos_mode}"
   for video in ${video_list}
   do
      if [ "${sideways_copy_videos_mode}" = "move" ] && [ "${delete_after_download}" = "true" ]
      then
         log_debug "   | Moving ${video} to ${video_path}/${video}"
         mv --update=none --preserve "${video}" "${video_path}/${video}"
      elif [ "${sideways_copy_videos_mode}" = "copy" ]
      then
         log_debug "   | Copying ${video} to ${video_path}/${video}"
         cp --update=none --preserve "${video}" "${video_path}/${video}"
      fi
   done
   IFS="${OLDIFS}"
}

sideways_copy_videos()
{
   # Copy videos sideways to alternate directory
   local video_list sorted_video_list
   log_info "Sideways copy videos to alternate directory..."
   if [ -z "${video_path}" ] 
   then
      log_error " - Video path is not configured. Cannot sideways copy all videos. Exiting."
      sleep 120
      exit 1
   elif [ ! -d "${video_path}" ]
   then
      log_error " - Video path configured does not exit: ${video_path}. Cannot sideways copy all videos. Exiting"
      sleep 120
      exit 1
   fi

   IFS=$'\n'
   video_list="$(grep "Downloaded /" /tmp/icloudpd/icloudpd_sync.log | grep -i ".mov$\|.mp4$" | grep -vi "hevc.mov$" | cut --delimiter " " --fields 9-)"
   sorted_video_list="$(for line in ${video_list}; do echo ${line}; done | sort --unique)"
   destination_directories=$(echo "${sorted_video_list}" | while read -r line
   do
      for level in $(seq 1 $(echo "${line}" | tr -cd '/' | wc -c))
      do
         echo "${line}" | cut -d'/' -f1-"${level}"
      done
   done | sort --unique)

   log_debug " - Creating destination folders..."
   for folder in ${destination_directories}
   do
      log_debug "   | Processing: ${folder}"
      if [ ! -d "${video_path}/${folder}" ]
      then
         log_debug "   | Creating: ${video_path}/${folder}"
         mkdir --parents "${video_path}/${folder}" >/dev/null
         chown --reference="${folder}" "${video_path}/${folder}"
         chmod --reference="${folder}" "${video_path}/${folder}"
      fi
   done

   log_debug " - Sideways copying videos with copy mode: ${sideways_copy_videos_mode}"
   for video in ${video_list}
   do
      if [ "${sideways_copy_videos_mode}" = "move" ] && [ "${delete_after_download}" = "true" ]
      then
         log_debug "   | Moving ${video} to ${video_path}/${video}"
         mv --update=none --preserve "${video}" "${video_path}/${video}"
      elif [ "${sideways_copy_videos_mode}" = "copy" ]
      then
         log_debug "   | Copying ${video} to ${video_path}/${video}"
         cp --update=none --preserve "${video}" "${video_path}/${video}"
      fi
   done
   IFS="${OLDIFS}"
}

synology_photos_app_fix()
{
   # Works for onestix. Do not obsolete
   IFS=$'\n'
   log_info "Fixing Synology Photos App import issue..."
   for heic_file in $(grep "Downloaded /" /tmp/icloudpd/icloudpd_sync.log | grep -i ".HEIC" | cut --delimiter " " --fields 9-)
   do
      log_debug "Create empty date/time reference file ${heic_file%.*}.TMP"
      run_as "touch --reference=\"${heic_file}\" \"${heic_file%.*}.TMP\""
      log_debug "Set time stamp for ${heic_file} to current: $(date)"
      run_as "touch \"${heic_file}\"" 
      log_debug "Set time stamp for ${heic_file} to original: $(date -r "${heic_file%.*}.TMP" +"%a %b %e %T %Y")"
      run_as "touch --reference=\"${heic_file%.*}.TMP\" \"${heic_file}\""
      log_debug "Removing temporary file ${heic_file%.*}.TMP"
      if [ -z "${persist_temp_files}" ]
      then
         rm "${heic_file%.*}.TMP"
      fi
   done
   IFS="${OLDIFS}"
}

convert_all_heic_files()
{
   IFS=$'\n'
   log_info "Convert all HEICs to JPEG, if required..."
   for heic_file in $(find "${download_path}" -type f -iname "*.HEIC" 2>/dev/null); do
      log_debug "HEIC file found: ${heic_file}"
      if [ "${heic_file##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      else
         file_extension='jpg'
      fi
      jpeg_file="${heic_file%.*}.${file_extension}"
      if [ -n "${jpeg_path}" ]
      then
         jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
         jpeg_directory="$(dirname "${jpeg_file}")"
         if [ ! -d "${jpeg_directory}" ]
         then
            mkdir --parents "${jpeg_directory}"
            chown "${user}:${group}" "${jpeg_directory}"
         fi
      fi
      if [ ! -f "${jpeg_file}" ]
      then
         log_info "Converting ${heic_file} to ${jpeg_file}"
         magick -quality "${jpeg_quality}" "${heic_file}" "${jpeg_file}"
         heic_date="$(date -r "${heic_file}" +"%a %b %e %T %Y")"
         log_debug "Timestamp of HEIC file: ${heic_date}"
         touch --reference="${heic_file}" "${jpeg_file}"
         log_debug "Setting timestamp of ${jpeg_file} to ${heic_date}"
         log_debug "Correct owner and group of ${jpeg_file} to ${user}:${group}"
         chown "${user}:${group}" "${jpeg_file}"
      fi
   done
   IFS="${OLDIFS}"
}

remove_all_jpeg_files()
{
   IFS=$'\n'
   log_warning "Remove all JPGs that have accompanying HEIC files. This could result in data loss if HEIC file name matches the JPG file name, but content does not"
   log_info "Waiting for 2mins before progressing. Please stop the container now, if this is not what you want to do..."
   sleep 120
   for heic_file in $(find "${download_path}" -type f -iname "*.HEIC" 2>/dev/null)
   do
      if [ "${heic_file##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      else
         file_extension='jpg'
      fi
      jpeg_file="${heic_file%.*}.${file_extension}"
      if [ -n "${jpeg_path}" ]
      then
         jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
      fi
      log_info "Removing ${jpeg_file}"
      if [ -f "${jpeg_file}" ]
      then
         rm "${jpeg_file}"
      fi
   done
   IFS="${OLDIFS}"
}

force_convert_all_heic_files()
{
   IFS=$'\n'
   log_warning "Force convert all HEICs to JPEG. This could result in data loss if JPG files have been edited on disk"
   log_info "Waiting for 2mins before progressing. Please stop the container now, if this is not what you want to do..."
   sleep 120
   for heic_file in $(find "${download_path}" -type f -iname "*.HEIC" 2>/dev/null); do
      if [ "${heic_file##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      else
         file_extension='jpg'
      fi
      jpeg_file="${heic_file%.*}.${file_extension}"
      if [ -n "${jpeg_path}" ]
      then
         jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
         jpeg_directory="$(dirname "${jpeg_file}")"
         if [ ! -d "${jpeg_directory}" ]
         then
            mkdir --parents "${jpeg_directory}"
            chown "${user}:${group}" "${jpeg_directory}"
         fi
      fi
      log_info "Converting ${heic_file} to ${jpeg_file}"
      if [ -f "${jpeg_file}" ]
      then
         rm "${jpeg_file}"
      fi
      magick -quality "${jpeg_quality}" "${heic_file}" "${jpeg_file}"
      heic_date="$(date -r "${heic_file}" +"%a %b %e %T %Y")"
      log_debug "Timestamp of HEIC file: ${heic_date}"
      touch --reference="${heic_file}" "${jpeg_file}"
      log_debug "Setting timestamp of ${jpeg_file} to ${heic_date}"
      log_debug "Correct owner and group of ${jpeg_file} to ${user}:${group}"
      chown "${user_id}:${group_id}" "${jpeg_file}"
   done
   IFS="${OLDIFS}"
}

force_convert_all_mnt_heic_files()
{
   IFS=$'\n'
   log_warning "Force convert all HEICs in /mnt directory to JPEG. This could result in data loss if JPG files have been edited on disk"
   log_info "Waiting for 2mins before progressing. Please stop the container now, if this is not what you want to do..."
   sleep 120
   for heic_file in $(find "/mnt" -type f -iname "*.HEIC" 2>/dev/null)
   do
      if [ "${heic_file##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      else
         file_extension='jpg'
      fi
      jpeg_file="${heic_file%.*}.${file_extension}"
      if [ -n "${jpeg_path}" ]
      then
         jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
      fi
      log_info "Converting ${heic_file} to ${jpeg_file}"
      rm "${jpeg_file}"
      magick -quality "${jpeg_quality}" "${heic_file}" "${jpeg_file}"
      heic_date="$(date -r "${heic_file}" +"%a %b %e %T %Y")"
      log_debug "Timestamp of HEIC file: ${heic_date}"
      touch --reference="${heic_file}" "${jpeg_file}"
      log_debug "Setting timestamp of ${jpeg_file} to ${heic_date}"
      log_debug "Correct owner and group of ${jpeg_file} to ${user}:${group}"
      chown "${user}:${group}" "${jpeg_file}"
   done
   IFS="${OLDIFS}"
}

correct_jpeg_timestamps()
{
   IFS=$'\n'
   log_info "Check and correct converted HEIC timestamps..."
   for heic_file in $(find "${download_path}" -type f -iname "*.HEIC" 2>/dev/null)
   do
      if [ "${heic_file##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      else
         file_extension='jpg'
      fi
      jpeg_file="${heic_file%.*}.${file_extension}"
      if [ -n "${jpeg_path}" ]
      then
         jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
      fi
      heic_date="$(date -r "${heic_file}" +"%a %b %e %T %Y")"
      log_debug "Timestamp of HEIC file: ${heic_date}"
      if [ -f "${jpeg_file}" ]
      then
         log_debug "JPEG file found: ${jpeg_file}"
         jpeg_date="$(date -r "${jpeg_file}" +"%a %b %e %T %Y")"
         log_debug "Timestamp of JPEG file: ${jpeg_date}"
         if [ "${heic_date}" != "${jpeg_date}" ]
         then
            log_info "Setting timestamp of ${jpeg_file} to ${heic_date}"
            touch --reference="${heic_file}" "${jpeg_file}"
         else
            log_debug "Time stamps match. Adjustment not required"
         fi
      fi
   done
   IFS="${OLDIFS}"
}

remove_recently_deleted_accompanying_files()
{
   IFS=$'\n'
   log_info "Deleting 'Recently Deleted' accompanying files (.JPG/_HEVC.MOV)..."
   for heic_file in $(grep "Deleted /" /tmp/icloudpd/icloudpd_sync.log | grep -i ".HEIC" | cut --delimiter " " --fields 9-)
   do
      # Remove trailing exlaimation mark
      heic_file="${heic_file/\!/}"
      if [ "${heic_file##*.}" = 'HEIC' ]
      then
         file_extension='JPG'
      elif [ "${heic_file##*.}" = 'heic' ]
      then
         file_extension='jpg'
      fi
      jpeg_file="${heic_file%.*}.${file_extension}"
      if [ -n "${jpeg_path}" ]
      then
         jpeg_file="${jpeg_file/${download_path}/${jpeg_path}}"
      fi
      if [ -f "${jpeg_file}" ]
      then
         log_debug "Deleting ${jpeg_file}"
         rm -f "${jpeg_file}"
      fi
      if [ -f "${heic_file%.*}_HEVC.MOV" ]
      then
         log_debug "Deleting ${heic_file%.*}_HEVC.MOV"
         rm -f "${heic_file%.*}_HEVC.MOV"
      fi
      if [ -f "${heic_file%.*}_hevc.mov" ]
      then
         log_debug "Deleting ${heic_file%.*}_hevc.mov"
         rm -f "${heic_file%.*}_hevc.mov"
      fi
   done
   log_info "Deleting 'Recently Deleted' accompanying files complete"
   IFS="${OLDIFS}"
}

remove_empty_directories()
{
   log_info "Deleting empty directories from ${download_path}..."
   find "${download_path}" -type d -empty -delete
   log_info "Deleting empty directories complete"
   if [ -n "${jpeg_path}" ]
   then
      log_debug "Deleting empty directories from ${jpeg_path}..."
      find "${jpeg_path}" -type d -empty -delete
      log_info "Deleting empty directories complete"
   fi
}

send_notification()
{
   local notification_classification notification_event notification_priority notification_message notification_result notification_files_preview_count notification_files_preview_type notification_files_preview_text
   notification_classification="${1}"
   notification_event="${2}"
   notification_priority="${3}"
   notification_message="${4}"
   notification_files_preview_count="${5}"
   notification_files_preview_type="${6}"
   notification_files_preview_text="${7}"
   notification_wecom_title="${8}"
   notification_wecom_digest="${9}"

   if [ "${notification_classification}" = "startup" ]
   then
      # notification_icon="\xE2\x96\xB6"
      notification_icon="▶️"
      # 启动成功通知封面/Image for Startup success
      thumb_media_id="$media_id_startup"
   elif [ "${notification_classification}" = "remotesync" ]
   then
      # notification_icon="\xE2\x96\xB6"
      notification_icon="▶️"
      # 启动成功通知封面/Image for Startup success
      thumb_media_id="$media_id_startup"
   elif [ "${notification_classification}" = "downloaded files" ]
   then
      # notification_icon="\xE2\x8F\xAC"
      notification_icon="⏬"
      # 下载通知封面/Image for downloaded files
      thumb_media_id="$media_id_download"
   elif [ "${notification_classification}" = "cookie expiration" ]
   then
      # notification_icon="\xF0\x9F\x9A\xA9"
      notification_icon="🚩"
      # cookie即将过期通知封面/Image for cookie expiration
      thumb_media_id="$media_id_expiration"
   elif [ "${notification_classification}" = "deleted files" ]
   then
      # notification_icon="\xE2\x9D\x8C"
      notification_icon="🗑️"
      # 删除文件通知封面/Image for deleted files
      thumb_media_id="$media_id_delete"
   elif [ "${notification_classification}" = "failure" ] || [ "${notification_classification}" = "cookie expired" ]
   then
      # notification_icon="\xF0\x9F\x9A\xA8"
      notification_icon="🚨"
      # 同步失败、cookiey已过期通知封面/Image for cookie expired or failure
      thumb_media_id="$media_id_warning"
   fi
   if [ -n "${notification_type}" ]
   then
      log_info "Sending ${notification_type_tc} ${notification_classification} notification"

      case "${notification_type}" in
         "prowl")
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" "${notification_url}"  \
                  --form apikey="${prowl_api_key}" \
                  --form application="${notification_title}" \
                  --form event="${notification_event}" \
                  --form priority="${notification_priority}" \
                  --form description="${notification_message}")"
            curl_exit_code="$?"
            ;;
         "pushover")
            if [ "${notification_priority}" = "2" ]; then
                  notification_priority=1
            fi
            if [ -n "${notification_files_preview_count}" ]; then
                  pushover_text="$(echo -e "${notification_icon} ${notification_event}\n${notification_message}\nMost recent ${notification_files_preview_count} ${notification_files_preview_type} files:\n${notification_files_preview_text}")"
            else
                  pushover_text="$(echo -e "${notification_icon} ${notification_event}\n${notification_message}")"
            fi
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" "${notification_url}"  \
                  --form-string "user=${pushover_user}" \
                  --form-string "token=${pushover_token}" \
                  --form-string "title=${notification_title}" \
                  --form-string "sound=${pushover_sound}" \
                  --form-string "priority=${notification_priority}" \
                  --form-string "message=${pushover_text}")"
            curl_exit_code="$?"
            ;;
         "telegram")
            if [ -n "${notification_files_preview_count}" ]; then
                  telegram_text="$(echo -e "${notification_icon} *${notification_title}*\n${notification_message//_/\\_}\nMost recent ${notification_files_preview_count} ${notification_files_preview_type} files:\n${notification_files_preview_text//_/\\_}")"
            else
                  telegram_text="$(echo -e "${notification_icon} *${notification_title}*\n${notification_message//_/\\_}")"
            fi
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" --request POST "${notification_url}" \
                  --data chat_id="${telegram_chat_id}" \
                  --data parse_mode="markdown" \
                  --data disable_notification="${disable_notification:=false}" \
                  --data text="${telegram_text}")"
            curl_exit_code="$?"
            unset disable_notification
            ;;
         "openhab")
            webhook_payload="$(echo -e "${notification_title} - ${notification_message}")"
            notification_result="$(curl -X 'PUT' --silent --output /dev/null --write-out "%{http_code}" "${notification_url}" \
                  --header 'content-type: text/plain' \
                  --data "${webhook_payload}")"
            curl_exit_code="$?"
            ;;
         "webhook")
            webhook_payload="$(echo -e "${notification_title} - ${notification_message}")"
            if [ "${webhook_insecure}" = "true" ]; then
                  notification_result="$(curl --silent --insecure --output /dev/null --write-out "%{http_code}" "${notification_url}" \
                     --header 'content-type: application/json' \
                     --data "{ \"${webhook_body}\" : \"${webhook_payload}\" }")"
            else
                  notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" "${notification_url}" \
                     --header 'content-type: application/json' \
                     --data "{ \"${webhook_body}\" : \"${webhook_payload}\" }")"
            fi
            curl_exit_code="$?"
            ;;
         "discord")
            if [ -n "${notification_files_preview_count}" ]; then
                  discord_text="${notification_message}\\nMost recent ${notification_files_preview_count} ${notification_files_preview_type} files:\\n${notification_files_preview_text//$'\n'/'\n'}"
            else
                  discord_text="$(echo -e "${notification_message}")"
            fi
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" --request POST "${notification_url}" \
                  --header 'content-type: application/json' \
                  --data "{ \"username\" : \"${notification_title}\" , \"avatar_url\" : \"https://raw.githubusercontent.com/Womabre/-unraid-docker-templates/master/images/photos_icon_large.png\" , \"embeds\" : [ { \"author\" : { \"name\" : \"${notification_event}\" } , \"color\" : 2061822 , \"description\": \"${discord_text}\" } ] }")"
            curl_exit_code="$?"
            ;;
         "dingtalk")
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" --request POST "${notification_url}" \
                  --header 'Content-Type: application/json' \
                  --data "{'msgtype': 'markdown','markdown': {'title':'${notification_title}','text':'## ${notification_title}\n${notification_message}'}}")"
            curl_exit_code="$?"
            ;;
         "iyuu")
            if [ -n "${notification_files_preview_count}" ]; then
                  iyuu_text="$(echo -e "${notification_icon} *${notification_title}*\n${notification_message}\nMost recent ${notification_files_preview_count} ${notification_files_preview_type} files:\n${notification_files_preview_text//_/\\_}")"
            else
                  iyuu_text="$(echo -e "${notification_icon} *${notification_title}*\n${notification_message}")"
            fi
            if [ "${fake_user_agent}" = "true" ]; then
                  notification_result="$(curl --silent --user-agent "${curl_user_agent}" --output /dev/null --write-out "%{http_code}" --request POST "${notification_url}" \
                     --data text="${notification_title}" \
                     --data desp="${iyuu_text}")"
            else
                  notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" --request POST "${notification_url}" \
                     --data text="${notification_title}" \
                     --data desp="${iyuu_text}")"
            fi
            curl_exit_code="$?"
            ;;
         "wecom")
            if [ "$(date +'%s')" -ge "$(date +'%s' -d "${wecom_token_expiry}")" ]; then
                  log_warning "${notification_type_tc} token has expired"
                  unset wecom_token
            fi
            if [ -z "${wecom_token}" ]; then
                  log_warning "Obtaining new ${notification_type_tc} token..."
                  if [ "${fake_user_agent}" = "true" ]; then
                     wecom_token="$(/usr/bin/curl --silent --user-agent "${curl_user_agent}" --get "${wecom_token_url}" | awk -F\" '{print $10}')"
                  else
                     wecom_token="$(/usr/bin/curl --silent --get "${wecom_token_url}" | awk -F\" '{print $10}')"
                  fi
                  wecom_token_expiry="$(date --date='2 hour')"
                  notification_url="${wecom_base_url}/cgi-bin/message/send?access_token=${wecom_token}"
                  log_info "${notification_type_tc} token: ${wecom_token}"
                  log_info "${notification_type_tc} token expiry time: $(date -d "${wecom_token_expiry}")"
                  log_info "${notification_type_tc} notification URL: ${notification_url}"
            fi
            syn_end_time="$(date '+%H:%M:%S')"
            syn_next_time="$(date +%H:%M:%S -d "${download_interval} seconds")"
            if [ -n "${notification_files_preview_count}" ]; then
                  log_info "Attempting creating preview count message body"
                  if [ "${icloud_china}" = "false" ]; then
                     wecom_text="$(echo -e "${notification_icon} *${notification_title}*\n${notification_message}\nMost recent ${notification_files_preview_count} ${notification_files_preview_type} files:\n${notification_files_preview_text//_/\\_}")"
                  else
                     notification_files_preview_text="${notification_files_preview_text//$'\n'/'<br/>'}"
                     wecom_text="$(echo -e "<font style=\"line-height:1.5\"><center><b><big><big>同步日志</big></big></b></font></center><center><b>${notification_message}</b></center><center>···················  <small>最近 ${notification_files_preview_count} 条${notification_files_preview_type}记录如下</small>  ····················</center><code><small>${notification_files_preview_text}</small></code><center>···················  <small>下次同步时间为 ${syn_next_time}</small>  ··················</center>")"
                  fi
            else
                  log_info "Attempting creating message body"
                  if [ "${icloud_china}" = "false" ]; then
                     wecom_text="$(echo -e "${notification_icon} *${notification_title}*\n${notification_message}")"
                  else
                     wecom_text="$(echo -e "${notification_message}")"
                  fi
            fi
            log_info "Attempting send..."
            if [ "${fake_user_agent}" = "true" ]; then
                  notification_result="$(curl --silent --user-agent "${curl_user_agent}" --output /dev/null --write-out "%{http_code}" --data-ascii "{\"touser\":\"${touser}\",\"msgtype\":\"mpnews\",\"agentid\":\"${agentid}\",\"mpnews\":{\"articles\":[{\"title\":\"${notification_wecom_title}\",\"thumb_media_id\":\"${thumb_media_id}\",\"author\":\"${syn_end_time}\",\"content_source_url\":\"${content_source_url}\",\"content\":\"${wecom_text}\",\"digest\":\"${notification_wecom_digest}\"}]},\"safe\":\"0\",\"enable_id_trans\":\"0\",\"enable_duplicate_check\":\"0\",\"duplicate_check_interval\":\"1800\"}" --url "${notification_url}")"
            else
                  notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" --data-ascii "{\"touser\":\"${touser}\",\"msgtype\":\"mpnews\",\"agentid\":\"${agentid}\",\"mpnews\":{\"articles\":[{\"title\":\"${notification_wecom_title}\",\"thumb_media_id\":\"${thumb_media_id}\",\"author\":\"${syn_end_time}\",\"content_source_url\":\"${content_source_url}\",\"content\":\"${wecom_text}\",\"digest\":\"${notification_wecom_digest}\"}]},\"safe\":\"0\",\"enable_id_trans\":\"0\",\"enable_duplicate_check\":\"0\",\"duplicate_check_interval\":\"1800\"}" --url "${notification_url}")"
            fi
            curl_exit_code="$?"
            log_info "Send result: ${notification_result}"
            ;;
         "gotify")
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" "${notification_url}"  \
                  -F "title=${notification_title}" \
                  -F "message=${notification_message}")"
            curl_exit_code="$?"
            ;;
         "bark")
            if [ -n "${notification_files_preview_count}" ]; then
                  notification_files_preview_text="$(echo "${notification_files_preview_text}" | tr '\n' ',')"
                  bark_text="$(echo -e "${notification_icon} ${notification_message} Most recent ${notification_files_preview_count} ${notification_files_preview_type} files: ${notification_files_preview_text}")"
            else
                  bark_text="$(echo -e "${notification_icon} ${notification_message}")"
            fi
            notification_result="$(curl --location --silent --output /dev/null --write-out "%{http_code}" "http://${bark_server}/push" \
                  -H 'Content-Type: application/json; charset=utf-8' \
                  -d "{ \"device_key\": \"${bark_device_key}\", \"title\": \"${notification_title}\", \"body\": \"${bark_text}\", \"category\": \"category\" }")"
            curl_exit_code="$?"
            ;;
         "msmtp")
            if [ -n "${notification_files_preview_count}" ]; then
                  notification_files_preview_text="$(echo "${notification_files_preview_text}" | tr '\n' ',')"
                  mail_text="$(echo -e "${notification_icon} ${notification_message} Most recent ${notification_files_preview_count} ${notification_files_preview_type} files: ${notification_files_preview_text}")"
            else
                  mail_text="$(echo -e "${notification_icon} ${notification_message}")"
            fi
            mail_from="${msmtp_from}"
            if [ -n "${msmtp_from_name}" ]; then
                  mail_from_name="$(printf "%s" "${msmtp_from_name}" | tr '\r\n' '  ' | sed 's/\\/\\\\/g; s/"/\\"/g')"
                  mail_from="\"${mail_from_name}\" <${msmtp_from}>"
            fi
            if [ -n "${msmtp_user}" ] && [ -n "${msmtp_pass}" ]; then
                  printf "From: %s\nTo: %s\nSubject: %s\n\n%s" "${mail_from}" "${msmtp_to}" "${notification_message}" "${mail_text}" | msmtp --host="${msmtp_host}" --port="${msmtp_port}" --user="${msmtp_user}" --passwordeval="echo -n ${msmtp_pass}" --from="${msmtp_from}" --auth="${msmtp_auth}" --tls="${msmtp_tls}" $msmtp_args -- "$msmtp_to"
            else
                  printf "From: %s\nTo: %s\nSubject: %s\n\n%s" "${mail_from}" "${msmtp_to}" "${notification_message}" "${mail_text}" | msmtp --host="${msmtp_host}" --port="${msmtp_port}" --from="${msmtp_from}" --auth="${msmtp_auth}" --tls="${msmtp_tls}" $msmtp_args -- "$msmtp_to"
            fi
            ;;
         "signal")
            if [ -n "${notification_files_preview_count}" ]; then
                  signal_text="$(echo -e "${notification_icon} ${notification_message}\nMost recent ${notification_files_preview_count} ${notification_files_preview_type} files:\n${notification_files_preview_text//$'\n'/'\n'}")"
            else
                  signal_text="$(echo -e "${notification_icon} ${notification_message}")"
            fi
            escaped_signal_text=$(printf "%s" "$signal_text" | sed ':a;N;$!ba;s/\r//g;s/\n/\\n/g')
            notification_result="$(curl --silent --output /dev/null --write-out "%{http_code}" --request POST "http://${signal_host}:${signal_port}/v2/send" \
                  --header 'Content-Type: application/json' \
                  --data "{\"message\": \"${escaped_signal_text}\", \"number\": \"${signal_number}\", \"recipients\": [ \"${signal_recipient}\" ]}")"
            curl_exit_code="$?"
            ;;
         *)
            log_warning "Unknown notification type: ${notification_type}"
            curl_exit_code=1
            ;;
      esac
   fi
   if [ -n "${notification_type}" ] && [ "${notification_type}" != "msmtp" ]
   then
      if [ "${notification_result:0:1}" -eq 2 ]
      then
         log_debug "${notification_type_tc} ${notification_classification} notification sent successfully"
      else
         log_error "${notification_type_tc} ${notification_classification} notification failed with http status code: ${notification_result} and curl exit code: ${curl_exit_code}"
         if [ "${notification_result}" = "000" ] && [ "${curl_exit_code}" = "6" ]
         then
            log_error " - HTTP status code '000' and curl exit code '6' means it cannot connect to the server. Please check your network settings"
         else
            if [ "${debug_logging}" != "true" ]
            then
               log_error "Please set debug_logging=true in your icloudpd.conf file then reproduce the error"
               log_error "***** Once you have captured this log file, please post it along with a description of your problem, here: https://github.com/boredazfcuk/docker-icloudpd/issues *****"
            else
               log_error "***** Please post the above debug log, along with a description of your problem, here: https://github.com/boredazfcuk/docker-icloudpd/issues *****"
            fi
         fi
         sleep 120
         exit 1
      fi
   fi
}

shell_quote()
{
   printf "'%s'" "$(printf '%s' "${1}" | sed "s/'/'\\\\''/g")"
}

command_line_builder()
{
   local size exclude_pattern saved_ifs had_globbing
   command_line="--directory ${download_path} --cookie-directory /config --domain ${auth_domain} --username ${apple_id} --no-progress-bar"
   if [ -n "${live_photo_directory}" ] && [ "${skip_live_photos}" != "false" ]
   then
      log_error "live_photo_directory cannot be used with skip_live_photos"
      exit 1
   fi
   if [ -n "${screenshot_directory}" ] && [ "${skip_screenshots}" != "false" ]
   then
      log_error "screenshot_directory cannot be used with skip_screenshots"
      exit 1
   fi
   if [ -n "${video_directory}" ] && [ "${skip_videos}" != "false" ]
   then
      log_error "video_directory cannot be used with skip_videos"
      exit 1
   fi
   if [ "${xmp_sidecar_only}" != "false" ] && {
      [ "${auto_delete}" != "false" ] ||
      [ "${delete_after_download}" != "false" ] ||
      { [ "${keep_icloud_recent_only}" = "true" ] && [ -n "${keep_icloud_recent_days}" ]; } ||
      [ -n "${until_found}" ]
   }
   then
      log_error "xmp_sidecar_only cannot be combined with auto_delete, delete_after_download, keep_icloud_recent_only or until_found"
      exit 1
   fi
   if [ "${photo_size}" = "original" ] || [ "${photo_size}" = "medium" ] || [ "${photo_size}" = "thumb" ] || [ "${photo_size}" = "adjusted" ] || [ "${photo_size}" = "alternative" ]
   then
      command_line="${command_line} --size ${photo_size}"
   else
      if [ -n "${photo_size}" ]
      then
         SAVE_IFS="$IFS"
         IFS=","
         for size in ${photo_size}
         do
            if [ "${size}" = "original" ] || [ "${size}" = "medium" ] || [ "${size}" = "thumb" ] || [ "${size}" = "adjusted" ] || [ "${size}" = "alternative" ]
            then
               log_debug "Adding photo size ${size} to size types"
               command_line="${command_line} --size ${size}"
            else
               log_warning "Photo size ${size} not recognised, disregarding"
            fi
         done
         IFS="$SAVE_IFS"
      else
         log_warning "Photo size is not specified, original will be downloaded by default"
      fi
   fi
   if [ "${set_exif_datetime}" != "false" ]
   then
      command_line="${command_line} --set-exif-datetime"
   fi
   if [ "${keep_unicode}" != "false" ]
   then
      command_line="${command_line} --keep-unicode-in-filenames"
   fi
   if [ "${live_photo_mov_filename_policy}" != "suffix" ]
   then
      command_line="${command_line} --live-photo-mov-filename-policy ${live_photo_mov_filename_policy}"
   fi
   if [ "${align_raw}" != "as-is" ]
   then
      command_line="${command_line} --align-raw ${align_raw}"
   fi
   if [ "${file_match_policy}" != "name-size-dedup-with-suffix" ]
   then
      command_line="${command_line} --file-match-policy ${file_match_policy}"
   fi
   if [ "${auto_delete}" != "false" ]
   then
      command_line="${command_line} --auto-delete"
   elif [ "${delete_after_download}" != "false" ]
   then
      command_line="${command_line} --delete-after-download"
   fi
   if [ "${keep_icloud_recent_only}" = "true" ] && [ -n "${keep_icloud_recent_days}" ]
   then
      command_line="${command_line} --keep-icloud-recent-days ${keep_icloud_recent_days}"
   fi
   if [ "${xmp_sidecar:-false}" != "false" ]
   then
      command_line="${command_line} --xmp-sidecar"
   fi
   if [ "${xmp_sidecar_only}" != "false" ]
   then
      command_line="${command_line} --xmp-sidecar-only"
   fi
   if [ "${skip_live_photos}" = "false" ]
   then
      if [ "${live_photo_size}" != "original" ]
      then
         command_line="${command_line} --live-photo-size ${live_photo_size}"
      fi
   else
      command_line="${command_line} --skip-live-photos"
   fi
   if [ "${skip_videos}" != "false" ]
   then
      command_line="${command_line} --skip-videos"
   fi
   if [ "${skip_screenshots}" != "false" ]
   then
      command_line="${command_line} --skip-screenshots"
   fi
   if [ -n "${exclude_filename}" ]
   then
      saved_ifs="${IFS}"
      case "$-" in
         *f*) had_globbing=true ;;
         *) had_globbing=false; set -f ;;
      esac
      IFS=','
      for exclude_pattern in ${exclude_filename}
      do
         if [ -n "${exclude_pattern}" ]
         then
            command_line="${command_line} --exclude-filename $(shell_quote "${exclude_pattern}")"
         fi
      done
      IFS="${saved_ifs}"
      if [ "${had_globbing}" = "false" ]
      then
         set +f
      fi
   fi
   if [ -n "${temp_suffix}" ] && [ "${temp_suffix}" != ".part" ]
   then
      command_line="${command_line} --temp-suffix $(shell_quote "${temp_suffix}")"
   fi
   if [ -n "${live_photo_directory}" ]
   then
      command_line="${command_line} --live-photo-directory $(shell_quote "${live_photo_directory}")"
   fi
   if [ -n "${screenshot_directory}" ]
   then
      command_line="${command_line} --screenshot-directory $(shell_quote "${screenshot_directory}")"
   fi
   if [ -n "${video_directory}" ]
   then
      command_line="${command_line} --video-directory $(shell_quote "${video_directory}")"
   fi
   if [ -z "${photo_album}" ] && [ -z "${photo_library}" ]
   then
      command_line="${command_line} --folder-structure ${folder_structure}"
   fi
   if [ -n "${until_found}" ]
   then
      command_line="${command_line} --until-found ${until_found}"
   fi
   if [ -n "${recent_only}" ]
   then
      command_line="${command_line} --recent ${recent_only}"
   fi
   if [ -n "${skip_created_after}" ]
   then
      command_line="${command_line} --skip-created-after ${skip_created_after}"
   fi
   if [ -n "${skip_created_before}" ]
   then
      command_line="${command_line} --skip-created-before ${skip_created_before}"
   fi
}

wait_for_next_download()
{
   local sleep_time
   sleep_time="${1}"
   if [ "${notification_type}" = "telegram" ] && [ "${telegram_polling}" = "true" ]
   then
      log_info "Monitoring ${notification_type_tc} for remote commands prefix: ${user}"
      listen_counter=0
      poll_sleep=30
      while [ "${listen_counter}" -lt "${sleep_time}" ]
      do
         # --- Check for Expect error ---
         if [ -f "/tmp/icloudpd/expect_error_flag" ]
         then
            log_debug "Expect script failed, error flag detected. Exiting loop."
            rm "/tmp/icloudpd/expect_error_flag"
            break
         fi
         if [ "${telegram_polling}" = "true" ]
         then
            unset latest_updates latest_update_ids break_while
            update_count=0
            telegram_update_id_offset="$(head -1 "${telegram_update_id_offset_file}")"
            log_debug "Polling Telegram for updates newer than: ${telegram_update_id_offset}"
            telegram_update_id_offset_inc=$((telegram_update_id_offset + 1))
            latest_updates="$(curl --request POST --silent --data "allowed_updates=message" --data "offset=${telegram_update_id_offset_inc}" "${telegram_base_url}/getUpdates" | jq .result[] 2>/dev/null)"
            if [ -n "${latest_updates}" ]
            then
               latest_update_ids="$(echo "${latest_updates}" | jq -r '.update_id')"
            fi
            if [ -n "${latest_update_ids}" ]
            then
               update_count="$(echo "${latest_update_ids}" | wc --lines)"
               log_debug "Updates to process: ${update_count}"
               if [ "${update_count}" -gt 0 ]
               then
                  for latest_update in ${latest_update_ids}
                  do
                     log_debug "Processing update: ${latest_update}"
                     check_update="$(echo "${latest_updates}" | jq ". | select(.update_id == ${latest_update}).message")"
                     check_update_text="$(echo "${check_update}" | jq -r .text)"
                     check_update_text_lc="$(echo "${check_update_text}" | tr '[:upper:]' '[:lower:]' | awk '{$1=$1; print}')"
                     log_debug "New message received: ${check_update_text}"
                     user_lc="$(echo "${user}" | tr '[:upper:]' '[:lower:]')"
                     if [ "${check_update_text_lc}" = "${user_lc}" ]
                     then
                        break_while=true
                        log_debug "Remote sync message match: ${check_update_text}"
                     elif  [ "${check_update_text_lc}" = "${user_lc} auth" ]
                     then
                        log_debug "Remote authentication message match: ${check_update_text}"
                        if [ "${icloud_china}" = "false" ]
                        then
                           send_notification "remotesync" "iCloudPD remote download initiated" "0" "iCloudPD has detected a remote authentication request for Apple ID: ${apple_id}"
                        else
                           send_notification "remotesync" "iCloudPD remote download initiated" "0" "iCloudPD将以Apple ID: ${apple_id}发起身份验证"
                        fi
			                     rm -f "/config/${cookie_file}" "/config/${cookie_file}.session"
                        log_debug "Starting remote authentication process"
                        /usr/bin/expect /opt/authenticate.exp &
                        poll_sleep=3
                     elif [ "$(expr match "${check_update_text_lc}" "^${user_lc} [0-9][0-9][0-9][0-9][0-9][0-9]$" >/dev/null; echo $?)" -eq 0 ]
                     then
                        mfa_code="$(echo "${check_update_text_lc}" | awk '{print $2}')"
                        printf "%s\n" "${mfa_code}" >> /tmp/icloudpd/expect_input.txt
                        listen_counter=$((listen_counter+2))
                        # additional sleeps mean sync time slips each time time a sync or auth is performed
                        # adding same amount of time to listen counter should prevent this from occurring
                        sleep 2
                        unset mfa_code
                        poll_sleep=30
                     elif [ "$(expr match "${check_update_text_lc}" "^${user_lc} [a-z]$" >/dev/null; echo $?)" -eq 0 ]
                     then
                        sms_choice="$(echo "${check_update_text_lc}" | awk '{print $2}')"
                        printf "%s\n" "${sms_choice}" >> /tmp/icloudpd/expect_input.txt
                        listen_counter=$((listen_counter+2))
                        # Same again
                        sleep 2
                        unset sms_choice
                        poll_sleep=3
                     else
                        log_debug "Ignoring message: ${check_update_text}"
                        poll_sleep=30
                     fi
                  done
                  echo -n "${latest_update}" > "${telegram_update_id_offset_file}"
                  if [ -n "${break_while}" ]
                  then
                     log_debug "Remote sync initiated"
                     if [ "${icloud_china}" = "false" ]
                     then
                        send_notification "remotesync" "iCloudPD remote download initiated" "0" "iCloudPD has detected a remote download request for Apple ID: ${apple_id}"
                        remote_sync_complete_notification=true
                     else
                        send_notification "remotesync" "iCloudPD remote download initiated" "0" "启动成功，开始同步当前 Apple ID 中的照片" "" "" "" "开始同步 ${name} 的 iCloud 图库" "Apple ID: ${apple_id}"
                     fi
                        poll_sleep=30
                     break
                  fi
               fi
            fi
         fi
         listen_counter=$((listen_counter+poll_sleep))
         # additional sleeps mean sync time slips each time time a sync or auth is performed
         # adding same amount of time to listen counter should prevent this from occurring
         sleep "${poll_sleep}"
      done
   else
      sleep "${sleep_time}"
   fi
}

healthcheck_ping_url()
{
   # $1: empty for success, or "start" or "fail"
   if [ -n "${1}" ]
   then
      echo "${healthcheck_url%/}/${1}"
   else
      echo "${healthcheck_url%/}"
   fi
}

healthcheck_ping()
{
   # $1: empty for success, or "start" or "fail". $2: message sent as the ping body
   if [ -z "${healthcheck_url}" ]
   then
      return 0
   fi
   if ! /usr/bin/curl --silent --fail --max-time 10 --retry 3 --output /dev/null --data-raw "${2}" "$(healthcheck_ping_url "${1}")"
   then
      # The URL is not logged: it identifies the check
      log_warning "Healthcheck ping failed: ${1:-success}"
   fi
}

synchronise_user()
{
   log_info "Sync user: ${user}"
   if [ "${download_delay}" -ne 0 ]
   then
      log_info "Delay for ${download_delay} minutes"
      sleep "${download_delay}m"
   fi
   while true
   do
      download_start_time="$(date +'%s')"
      download_time="$(date +%s -d '+15 minutes')"
      unset authentication_required
      log_info "Download starting at $(date +%H:%M:%S -d "@${download_start_time}")"
      healthcheck_ping start
      source <(grep debug_logging "${config_file}")
      chown -R "${user_id}:${group_id}" "/config"
      check_keyring_exists
      if [ "${authentication_type}" = "MFA" ]
      then
         log_debug "Check MFA Cookie"
         valid_mfa_cookie=false
         while [ "${valid_mfa_cookie}" = "false" ] && [ -z "${authentication_required}" ]
         do
            check_multifactor_authentication_cookie
         done
      fi
      if [ -n "${authentication_required}" ]
      then
         reauthentication_reminder
         healthcheck_ping fail "Authentication required"
         unset remote_sync_complete_notification
         if [ "${single_pass:-false}" = "true" ]
         then
            log_error "Single Pass mode set and authentication is required, exiting"
            exit 1
         fi
         download_end_time="$(date +'%s')"
         sleep_time="$((download_interval - download_end_time + download_start_time))"
         log_info "Next authentication check at $(date +%H:%M:%S -d "${sleep_time} seconds")"
         wait_for_next_download "${sleep_time}"
         continue
      fi
      check_mount
      if [ "${skip_check}" = "false" ] && [ "${xmp_sidecar_only}" = "false" ]
      then
         check_files
      else
         if [ "${xmp_sidecar_only}" != "false" ] && [ "${skip_check}" = "false" ]
         then
            log_info "XMP-only mode: skipping the new-file check"
         fi
         check_exit_code=0
         check_files_count=1
      fi
      if [ "${check_exit_code}" -eq 0 ]
      then
         if [ "${check_files_count}" -gt 0 ]
         then
            log_debug "Starting download of new files for user: ${user}"
            log_debug "Downloading new files using password stored in keyring file..."
            >/tmp/icloudpd/icloudpd_download_error
            IFS=$'\n'
            if [ -n "${photo_album}" ]
            then
               log_debug "Starting Photo Album download"
               download_albums
            elif [ -n "${photo_library}" ]
            then
               log_debug "Starting Photo Library download"
               download_libraries
            else
               log_debug "Starting Photo download"
               download_photos
            fi
            download_exit_code="$(cat /tmp/icloudpd/icloudpd_download_exit_code)"
            if [ "${download_exit_code}" -gt 0 ] || [ -s /tmp/icloudpd/icloudpd_download_error ]
            then
               log_error "Failed to download new files"
               healthcheck_ping fail "Failed to download new files: $(head -c 1000 /tmp/icloudpd/icloudpd_download_error)"
               download_failed=true
               log_error " - Can you log into ${icloud_domain} without receiving pop-up notifications?"
               log_error "Error debugging info:"
               log_error "$(cat /tmp/icloudpd/icloudpd_download_error)"
               if [ "${debug_logging}" != "true" ]
               then
                  log_error "Please set debug_logging=true in your icloudpd.conf file then reproduce the error"
                  log_error "***** Once you have captured this log file, please post it along with a description of your problem, here: https://github.com/boredazfcuk/docker-icloudpd/issues *****"
               else
                  log_error "***** Please post the above debug log, along with a description of your problem, here: https://github.com/boredazfcuk/docker-icloudpd/issues *****"
               fi
               if [ "${icloud_china}" = "false" ]
               then
                  send_notification "failure" "iCloudPD container failure" "1" "iCloudPD failed to download new files for Apple ID: ${apple_id}"
               else
                  # 结束时间、下次同步时间
                  syn_end_time="$(date '+%H:%M:%S')"
                  syn_next_time="$(date +%H:%M:%S -d "${download_interval} seconds")"
                  send_notification "failure" "iCloudPD container failure" "1" "从 iCloud 图库下载新照片失败，将在 ${syn_next_time} 再次尝试" "" "" "" "下载 ${name} 的 iCloud 图库新照片失败" "将在 ${syn_next_time} 再次尝试"
               fi
            else
               if [ -n "${download_notifications}" ]
               then
                  downloaded_files_notification
               fi
               if [ "${synology_photos_app_fix}" = "true" ]
               then
                  synology_photos_app_fix
               fi
               if [ "${convert_heic_to_jpeg}" != "false" ]
               then
                  log_info "Convert HEIC files to JPEG"
                  convert_downloaded_heic_to_jpeg
               fi
               if [ "${sideways_copy_videos}" = "true" ]
               then
                  log_info "Copy videos sideways to: ${video_path}"
                  sideways_copy_videos
               fi
               if [ "${nextcloud_upload}" = "true" ]
               then
                  nextcloud_sync
               fi
               if [ -n "${delete_notifications}" ]
               then
                  deleted_files_notification
               fi
               if [ "${delete_accompanying}" = "true" ] && [ "${folder_structure}" != "none" ] && [ "${set_exif_datetime}" = "false" ]
               then
                  remove_recently_deleted_accompanying_files
               fi
               if [ "${delete_empty_directories}" = "true" ] && [ "${folder_structure}" != "none" ]
               then
                  remove_empty_directories
               fi
               log_info "Download complete for ${user}"
               if [ -n "${notification_type}" ] && [ "${remote_sync_complete_notification}" = "true" ]
               then
                  send_notification "remotesync" "iCloudPD remote download complete" "0" "iCloudPD has completed a remote download request for Apple ID: ${apple_id}"
                  unset remote_sync_complete_notification
               fi
            fi
            login_counter=$((login_counter + 1))
         fi
      fi
      check_web_cookie
      log_info "Web cookie expires: ${web_cookie_expire_date/ / @ }"
      if [ "${authentication_type}" = "MFA" ]
      then
         display_multifactor_authentication_expiry
      fi
      log_debug "iCloud login counter = ${login_counter}"
      if [ "${check_failed:-false}" = "true" ]
      then
         healthcheck_ping fail "Failed check for new files: $(head -c 1000 /tmp/icloudpd/icloudpd_check_error)"
      elif [ "${download_failed:-false}" = "false" ]
      then
         healthcheck_ping "" "Download complete"
      fi
      download_end_time="$(date +'%s')"
      log_info "Download ended at $(date +%H:%M:%S -d "@${download_end_time}")"
      log_info "Total time taken: $(date +%H:%M:%S -u -d "@$((download_end_time - download_start_time))")"
      if [ "${single_pass:-false}" = "true" ]
      then
         log_debug "Single Pass mode set, exiting"
         exit 0
      else
         sleep_time="$((download_interval - download_end_time + download_start_time))"
         if [ "${sleep_time}" -ge "72000" ]
         then
            log_info "Next download at $(date +%c -d "${sleep_time} seconds")"
         else
            log_info "Next download at $(date +%H:%M:%S -d "${sleep_time} seconds")"
         fi
         unset check_exit_code check_files_count download_exit_code download_failed check_failed
         unset new_files
         wait_for_next_download "${sleep_time}"
      fi
   done
}

sanitise_launch_parameters()
{
   if [ -n "${script_launch_parameters}" ]
   then
      case "$(echo "${script_launch_parameters}" | tr '[:upper:]' '[:lower:]')" in
         "--initialise"|"--initialize"|"--init"|"--remove-keyring"|"--convert-all-heics"|"--remove-all-jpgs"|"--force-convert-all-heics"|"--force-convert-all-mnt-heics"|"--correct-jpeg-time-stamps"|"--upload-library-to-nextcloud"|"--sideways-copy-all-videos"|"--list-albums"|"--list-libraries"|"--enable-debugging"|"--disable-debugging")
            log_info "Script launch parameters: ${script_launch_parameters}"
         ;;
         *)
            log_warning "Ignoring invalid launch parameter specified: ${script_launch_parameters}"
            log_warning "Please do not specify the above parameter when launching the container. Continuing in 2 minutes"
            sleep 120
            unset script_launch_parameters
         ;;
      esac
   fi
}

enable_debug_logging()
{
   sed -i 's/debug_logging=.*/debug_logging=true/' "${config_file}"
   log_info "Debug logging enabled"
}

disable_debug_logging()
{
   sed -i 's/debug_logging=.*/debug_logging=false/' "${config_file}"
   log_info "Debug logging disabled"
}

run_if_true()
{
    flag="$1"
    message="$2"
    func="$3"

    [ "${flag}" = "true" ] || return 0
    log_info "${message}"
    $func
    log_info "${message} complete"
    exit 0
}

run_action()
{
    log_info "$1"
    "$2"
    log_info "$3"
    exit 0
}

##### Script #####
script_launch_parameters="${1}"
if [ -n "${2}" ]
then
   log_warning "Only a single command line parameter is supported at this time. Only processing: ${script_launch_parameters}"
fi
parameter="$(echo "${script_launch_parameters}" | tr '[:upper:]' '[:lower:]')"
case $parameter in
    "--initialise"|"--initialize"|"--init") action="initialise_container" ;;
    "--remove-keyring") action="delete_password" ;;
    "--convert-all-heics") action="convert_all_heics" ;;
    "--remove-all-jpgs") action="remove_all_jpgs" ;;
    "--force-convert-all-heics") action="force_convert_all_heics" ;;
    "--force-convert-all-mnt-heics") action="force_convert_all_mnt_heics" ;;
    "--correct-jpeg-time-stamps") action="correct_jpeg_time_stamps" ;;
    "--enable-debugging") action="enable_debugging" ;;
    "--disable-debugging") action="disable_debugging" ;;
    "--upload-library-to-nextcloud") action="nextcloud_upload_library" ;;
    "--sideways-copy-all-videos") action="sideways_copy_all_videos" ;;
    "--list-albums") action="list_albums" ;;
    "--list-libraries") action="list_libraries" ;;
    "--help") "$(which more)" "/opt/CONFIGURATION.md"; exit 0; ;;
    *) action="" ;;
esac

initialise_script
sanitise_launch_parameters
if [ "${action}" = "delete_password" ]
then
   run_action "Deleting password from keyring" delete_password "Password deletion complete"
fi
configure_password
case ${action} in
    initialise_container) run_action "Starting container initialisation" generate_cookie "Container initialisation complete" ;;
    enable_debugging) run_action "Enabling debug logging" enable_debug_logging "" ;;
    disable_debugging) run_action "Disabling debug logging" disable_debug_logging "" ;;
    convert_all_heics) run_action "Converting all HEICs to JPG" convert_all_heic_files "HEIC to JPG conversion complete" ;;
    remove_all_jpgs) run_action "Forcing removal of JPG files if accompanying HEIC exists" remove_all_jpeg_files "Forced removal of JPG files complete" ;;
    force_convert_all_heics) run_action "Forcing HEIC to JPG conversion" force_convert_all_heic_files "Forced HEIC to JPG conversion complete" ;;
    force_convert_all_mnt_heics) run_action "Forcing HEIC to JPG conversion of all files in mount path" force_convert_all_mnt_heic_files "Forced HEIC to JPG conversion of all files in mount path complete" ;;
    correct_jpeg_time_stamps) run_action "Correcting timestamps for JPEG files in ${download_path}" correct_jpeg_timestamps "JPEG timestamp correction complete" ;;
    nextcloud_upload_library) run_action "Uploading library to Nextcloud" nextcloud_upload_library "Uploading library to Nextcloud complete" ;;
    sideways_copy_all_videos) run_action "Copying all videos sideways" sideways_copy_all_videos "Sideways copying of all videos complete" ;;
    list_albums|list_libraries) "${action}"; exit 0 ;;
esac
check_mount
command_line_builder
check_keyring_exists
synchronise_user
