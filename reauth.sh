#!/bin/ash

run_as()
{
   local command_to_run
   command_to_run="${1}"
   if [ "$(id -u)" = 0 ]
   then
      su "${user:-user}" -s /bin/ash -c "${command_to_run}"
   else
      /bin/ash -c "${command_to_run}"
   fi
}

backup_cookies()
{
   local suffix target
   for suffix in "" ".session"
   do
      target="${config_dir}/${cookie_file}${suffix}"
      if [ -f "${target}" ]
      then
         if [ -f "${target}.pre-reauth" ]
         then
            rm -f "${target}"
         else
            mv "${target}" "${target}.pre-reauth"
         fi
      fi
   done
}

restore_cookies()
{
   local suffix target
   for suffix in "" ".session"
   do
      target="${config_dir}/${cookie_file}${suffix}"
      if [ -f "${target}.pre-reauth" ]
      then
         mv "${target}.pre-reauth" "${target}"
      else
         rm -f "${target}"
      fi
   done
}

discard_cookie_backups()
{
   rm -f "${config_dir}/${cookie_file}.pre-reauth" "${config_dir}/${cookie_file}.session.pre-reauth"
}

reauth_user()
{
   local reauth_exit_code
   mkdir -p /tmp/icloudpd
   rm -f /tmp/icloudpd/reauth.log /tmp/icloudpd/reauth_exit_code
   trap 'restore_cookies; rm -f /tmp/icloudpd/reauth.log /tmp/icloudpd/reauth_exit_code; exit 130' INT TERM
   backup_cookies
   run_as "(/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory ${config_dir} --auth-only --domain ${auth_domain}; echo \$? >/tmp/icloudpd/reauth_exit_code) | tee /tmp/icloudpd/reauth.log"
   reauth_exit_code="$(cat /tmp/icloudpd/reauth_exit_code 2>/dev/null || echo 1)"
   if [ "${reauth_exit_code:-1}" -eq 0 ] && grep -q "Authentication completed successfully" /tmp/icloudpd/reauth.log 2>/dev/null
   then
      discard_cookie_backups
   else
      restore_cookies
      echo "Re-authentication failed; previous cookie files restored." >&2
      if [ "${reauth_exit_code:-1}" -eq 0 ]
      then
         reauth_exit_code=1
      fi
   fi
   trap - INT TERM
   rm -f /tmp/icloudpd/reauth.log /tmp/icloudpd/reauth_exit_code
   return "${reauth_exit_code}"
}

config_dir="/config"
user="$(grep "^user=" "${config_dir}/icloudpd.conf" | awk -F= '{print $2}')"
apple_id="$(grep apple_id "${config_dir}/icloudpd.conf" | awk -F= '{print $2}')"
auth_china="$(grep auth_china "${config_dir}/icloudpd.conf" | awk -F= '{print $2}')"
user="$(grep "^user=" /config/icloudpd.conf | awk -F= '{print $2}')"
apple_id="$(grep "^apple_id=" /config/icloudpd.conf | awk -F= '{print $2}')"
auth_china="$(grep "^auth_china=" /config/icloudpd.conf | awk -F= '{print $2}')"
mfa_no_auto_push="$(grep -m1 '^mfa_no_auto_push=' /config/icloudpd.conf | cut -d= -f2-)"
cookie_file="$(echo -n "${apple_id//[^a-z0-9_]/}")"
auth_domain="com"
mfa_options=""

if [ "${auth_china:-false}" = "true" ]
then
   auth_domain="cn"
fi

reauth_user
if [ "${mfa_no_auto_push:-false}" = "true" ]
then
   mfa_options="--mfa-no-auto-push"
fi

if [ -f "/config/${cookie_file}" ]
then
   rm "/config/${cookie_file}"
fi

if [ -f "/config/${cookie_file}.session" ]
then
   rm "/config/${cookie_file}.session"
fi

run_as "/opt/icloudpd/bin/icloudpd --username ${apple_id} --cookie-directory /config --auth-only --domain ${auth_domain} ${mfa_options} | tee /tmp/icloudpd/reauth.log"

rm /tmp/icloudpd/reauth.log
