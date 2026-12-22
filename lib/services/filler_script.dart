import 'dart:convert';
import '../models/models.dart';

/// ইন-অ্যাপ ফিলারের JavaScript। প্রোফাইলের মান JSON হিসেবে বসে,
/// পেজের ভেতরে ধাপে ধাপে ঘর পূরণ হয় (dependent dropdown-সহ)।
/// অগ্রগতি FillerProgress চ্যানেলে Flutter-এ ফেরত আসে:
/// {filled, total, done, unresolved:[ঘরের নাম]} — মান কখনো ফেরত আসে না।
String buildFillerScript(ApplicantProfile profile) {
  final data = <String, String>{};
  for (final f in ApplicantProfile.fields) {
    final v = profile.valueForAutofill(f.key);
    if (v.isNotEmpty) data[f.key] = v;
  }
  for (final k in [...ApplicantProfile.hasKeys, 'gradApplicable', 'mastersApplicable', 'confirmMobile']) {
    final v = profile.valueForAutofill(k);
    if (v.isNotEmpty) data[k] = v;
  }
  return _script.replaceAll('__DATA__', jsonEncode(data));
}

const _script = r'''
(function(){
  var DATA = __DATA__;
  function post(o){ try{ FillerProgress.postMessage(JSON.stringify(o)); }catch(e){} }
  function norm(s){ return (s||'').toString().toLowerCase().replace(/[.`'’‘]/g,'').replace(/[^a-z0-9\u0980-\u09FF]+/g,' ').trim().replace(/\s+/g,' '); }
  function visible(el){
    if(!el) return false;
    if(el.type==='hidden') return false;
    var r = el.getBoundingClientRect();
    if(r.width===0 && r.height===0) return false;
    var st = window.getComputedStyle(el);
    return st.display!=='none' && st.visibility!=='hidden';
  }
  function labelText(el){
    var cached=_labelCache.get(el);
    if(cached!==undefined) return cached;
    var parts=[];
    if(el.id){ var l=document.querySelector('label[for="'+CSS.escape(el.id)+'"]'); if(l) parts.push(l.innerText||l.textContent||''); }
    var wrap = el.closest('label'); if(wrap) parts.push(wrap.innerText||'');
    parts.push(el.getAttribute('aria-label')||'');
    parts.push(el.placeholder||'');
    parts.push(el.name||''); parts.push(el.id||'');
    var row = el.closest('tr, .form-group, .row, li, td, div');
    if(row){ var t=(row.innerText||'').slice(0,200); parts.push(t); }
    var joined=parts.join(' ');
    _labelCache.set(el, joined);
    return joined;
  }
  function sectionOf(el){
    var s = ((el.name||'')+' '+(el.id||'')).toLowerCase();
    if(/permanent/.test(s)) return 'permanent';
    if(/present/.test(s)) return 'present';
    var node = el;
    for(var i=0;i<6 && node;i++){
      var prev = node.previousElementSibling;
      var hops=0;
      while(prev && hops<8){
        var t=(prev.innerText||prev.textContent||'').toLowerCase();
        if(/permanent|স্থায়ী/.test(t)) return 'permanent';
        if(/present|বর্তমান/.test(t)) return 'present';
        if(/masters|মাস্টার্স/.test(t)) return 'masters';
        if(/graduation|স্নাতক/.test(t)) return 'grad';
        if(/j\.?s\.?c|jsc|j\.?d\.?c|jdc/.test(t)) return 'jsc';
        if(/h\.?s\.?c|hsc/.test(t)) return 'hsc';
        if(/s\.?s\.?c|ssc/.test(t)) return 'ssc';
        prev = prev.previousElementSibling; hops++;
      }
      node = node.parentElement;
    }
    return '';
  }
  function levelOf(el){
    var s=((el.name||'')+' '+(el.id||'')+' '+labelText(el)).toLowerCase();
    // JSC আগে — JSC ঘরে SSC তথ্য কখনো যাবে না, শনাক্তকরণে ভুল চলবে না।
    if(/jsc|j\.s\.c|jdc|j\.d\.c/.test(s)) return 'jsc';
    if(/masters|মাস্টার্স/.test(s)) return 'masters';
    if(/graduation|স্নাতক|honors|bachelor/.test(s)) return 'grad';
    if(/hsc|h\.s\.c/.test(s)) return 'hsc';
    if(/ssc|s\.s\.c/.test(s)) return 'ssc';
    if(el.tagName==='SELECT'){
      var opts='';
      for(var i=0;i<el.options.length;i++) opts+=' '+(el.options[i].text||'').toLowerCase();
      if(/j\.s\.c|jsc|j\.d\.c|jdc/.test(opts)) return 'jsc';
      if(/h\.s\.c|hsc/.test(opts) && !/s\.s\.c/.test(opts.replace(/h\.s\.c/g,''))) return 'hsc';
      if(/s\.s\.c|ssc/.test(opts)) return 'ssc';
    }
    var sec = sectionOf(el);
    return (sec==='jsc'||sec==='ssc'||sec==='hsc'||sec==='grad'||sec==='masters') ? sec : '';
  }
  var _pageHasJsc=null;
  function pageHasJsc(){
    if(_pageHasJsc!==null) return _pageHasJsc;
    _pageHasJsc = fields().some(function(el){ return levelOf(el)==='jsc'; });
    return _pageHasJsc;
  }
  function fire(el){
    el.dispatchEvent(new Event('input',{bubbles:true}));
    el.dispatchEvent(new Event('change',{bubbles:true}));
  }
  function setText(el, val){
    var proto = el.tagName==='TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    var desc = Object.getOwnPropertyDescriptor(proto,'value');
    if(desc && desc.set) desc.set.call(el, val); else el.value = val;
    fire(el);
  }
  function pickOption(sel, val){
    var want = norm(val);
    for(var i=0;i<sel.options.length;i++){
      var o = sel.options[i];
      if(norm(o.text)===want || norm(o.value)===want){ sel.selectedIndex=i; fire(sel); return true; }
    }
    for(var j=0;j<sel.options.length;j++){
      var o2 = sel.options[j];
      if(norm(o2.text).indexOf(want)>=0 && want.length>2){ sel.selectedIndex=j; fire(sel); return true; }
    }
    return false;
  }
  function sleep(ms){ return new Promise(function(r){ setTimeout(r,ms); }); }
  async function waitOption(sel, val, ms){
    var end = Date.now()+ms;
    while(Date.now()<end){
      if(pickOption(sel,val)) return true;
      await sleep(60);
    }
    return pickOption(sel,val);
  }
  var _fieldsCache=null;
  var _labelCache=new WeakMap();
  function fields(){
    if(_fieldsCache) return _fieldsCache;
    _fieldsCache = Array.prototype.slice.call(document.querySelectorAll('input,select,textarea')).filter(function(el){
      if(!visible(el)) return false;
      var t=(el.type||'').toLowerCase();
      if(t==='file'||t==='submit'||t==='button'||t==='image'||t==='reset') return false;
      if(/captcha/i.test((el.name||'')+(el.id||'')+labelText(el))) return false;
      return true;
    });
    return _fieldsCache;
  }
  function refreshFields(){ _fieldsCache=null; _labelCache=new WeakMap(); }
  function findField(def){
    var cands=[];
    fields().forEach(function(el){
      var tag = el.tagName.toLowerCase();
      if(def.selectOnly && tag!=='select') return;
      if(def.inputOnly && tag==='select') return;
      var txt = norm(labelText(el));
      var score=0;
      def.kw.forEach(function(k){ if(txt.indexOf(norm(k))>=0) score+=k.length; });
      if(score===0) return;
      cands.push({el:el, score:score});
    });
    if(def.pairOrder!==undefined && cands.length>def.pairOrder){
      return cands[def.pairOrder].el;
    }
    var best=null, bestScore=0;
    cands.forEach(function(c){
      var el=c.el, score=c.score;
      if(def.section){
        var sec = sectionOf(el);
        if(def.section==='present'||def.section==='permanent'){
          if(sec && sec!==def.section) return;
          if(!sec && !new RegExp(def.section).test(((el.name||'')+(el.id||'')).toLowerCase())) score-=5;
        } else {
          var lv = levelOf(el);
          if(lv && lv!==def.section) return;
          // JSC ঘর থাকা পেজে অচেনা শিক্ষা-ঘর অস্পষ্ট — ভুল এড়াতে বসানো হবে না।
          // JSC-র ঘরে শুধু নিশ্চিত JSC শনাক্ত হলেই বসবে।
          if(!lv && (def.section==='jsc' || pageHasJsc())) return;
        }
      }
      if(score>bestScore){ bestScore=score; best=el; }
    });
    return best;
  }
  async function waitField(def, ms){
    var end=Date.now()+ms;
    while(Date.now()<end){
      var el=findField(def);
      if(el) return el;
      await sleep(60);
    }
    return findField(def);
  }
  function dobFor(el, val){
    if((el.type||'').toLowerCase()==='date'){
      var m = val.match(/(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})/);
      if(m) return m[3]+'-'+m[2].padStart(2,'0')+'-'+m[1].padStart(2,'0');
      return val;
    }
    return val;
  }
  // কোন section-এর নিচে element-টা আছে: document order-এ সবচেয়ে কাছের
  // আগের ছোট heading লেখা দেখে। Graduation/Masters-এর "If Applicable"
  // checkbox আলাদা করে চিনতে এটাই লাগে।
  function headingLevelBefore(el){
    var heads=document.querySelectorAll('h1,h2,h3,h4,h5,legend,th,td,div,span,p,label');
    var found='';
    for(var i=0;i<heads.length;i++){
      var h=heads[i];
      if(h===el) continue;
      if(!(h.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING)) continue;
      var t=norm(h.innerText||h.textContent||'');
      if(!t || t.length>80) continue;
      if(/masters|মাস্টার্স/.test(t)) found='masters';
      else if(/graduation|স্নাতক/.test(t)) found='grad';
      else if(/(ssc|hsc|jsc)/.test(t) && /(level|equivalent)/.test(t)) found='other';
    }
    return found;
  }
  // "If Applicable" checkbox খোঁজা। আগে generic findField সব ঘরের মধ্যে
  // score মিলিয়ে বাছত — Graduation section-এর select/input ঘরের row
  // লেখাতেও "graduation + if applicable" থাকায় checkbox-এর বদলে ওই
  // ঘরটাই বাছা হয়ে যেত, তারপর "Yes" option না পেয়ে mark-ই হতো না।
  // এখন শুধু checkbox-গুলোর মধ্যেই খোঁজা হয়, লুকানো (custom style)
  // checkbox-ও বাদ যায় না।
  function applicableBox(level){
    var boxes=document.querySelectorAll('input[type=checkbox]');
    var best=null, bestScore=0;
    for(var i=0;i<boxes.length;i++){
      var b=boxes[i];
      var idname=((b.name||'')+' '+(b.id||'')).toLowerCase();
      if(/same|declaration|agree|premium/.test(idname)) continue;
      var txt=norm(labelText(b)+' '+idname);
      if(/same as present|declaration|i agree/.test(txt)) continue;
      if(level==='grad' && /master/.test(idname)) continue;
      if(level==='masters' && /grad/.test(idname) && !/post/.test(idname)) continue;
      var score=0;
      if(txt.indexOf('if applicable')>=0) score+=20;
      if(level==='grad' && /grad/.test(idname)) score+=30;
      if(level==='masters' && /master/.test(idname)) score+=30;
      var lv=headingLevelBefore(b);
      if(lv===level) score+=25;
      else if(lv) continue;
      if(score>bestScore){ bestScore=score; best=b; }
    }
    return bestScore>=20 ? best : null;
  }
  async function fillOne(def){
    var val = DATA[def.key];
    if(!val) return true;
    if(def.checkboxOnly){
      var box=null, endBox=Date.now()+(def.wait||3000);
      while(Date.now()<endBox){
        box=applicableBox(def.section);
        if(box) break;
        await sleep(100);
      }
      if(!box) return false;
      try{ box.scrollIntoView({block:'center', behavior:'auto'}); }catch(e){}
      if(!box.checked){
        var lab = box.id ? document.querySelector('label[for="'+CSS.escape(box.id)+'"]') : box.closest('label');
        if(!visible(box) && lab) lab.click(); else box.click();
        await sleep(300);
        if(!box.checked){ box.checked=true; fire(box); await sleep(300); }
      }
      refreshFields();
      return box.checked;
    }
    var el = await waitField(def, def.wait||1500);
    if(!el) return !!def.optional;
    try{ el.scrollIntoView({block:'center', behavior:'auto'}); el.style.outline='2px solid #2e7d32'; setTimeout(function(){ el.style.outline=''; }, 700); }catch(e){}
    var tag = el.tagName.toLowerCase();
    var type = (el.type||'').toLowerCase();
    if(tag==='select'){
      var okSel = await waitOption(el, val, def.wait||5000);
      refreshFields();
      return okSel;
    }
    if(type==='radio'||type==='checkbox'){
      var name = el.name;
      var group = name ? document.querySelectorAll('input[name="'+CSS.escape(name)+'"]') : [el];
      var want = norm(val);
      for(var i=0;i<group.length;i++){
        var r=group[i];
        var lab = norm(labelText(r)+' '+(r.value||''));
        if(lab.indexOf(want)>=0 || norm(r.value)===want || (type==='checkbox' && want==='yes')){
          if(!r.checked){ r.click ? r.click() : (r.checked=true, fire(r)); }
          refreshFields(); return r.checked;
        }
      }
      return false;
    }
    if(def.key==='dob') val = dobFor(el,val);
    setText(el,val);
    return norm(el.value)===norm(val) || (el.value||'').length>0;
  }
  var DEFS = [
    {key:'nameEn', inputOnly:true, bn:'নাম (ইংরেজি)', kw:["applicant name","applicant's name","name english","full name"]},
    {key:'nameBn', inputOnly:true, bn:'নাম (বাংলা)', kw:['name bangla','নাম (বাংলা)','bangla name']},
    {key:'fatherEn', inputOnly:true, bn:'পিতার নাম (ইংরেজি)', kw:["father's name","father name"]},
    {key:'fatherBn', inputOnly:true, bn:'পিতার নাম (বাংলা)', kw:['father bangla','পিতার নাম (বাংলা)']},
    {key:'motherEn', inputOnly:true, bn:'মাতার নাম (ইংরেজি)', kw:["mother's name","mother name"]},
    {key:'motherBn', inputOnly:true, bn:'মাতার নাম (বাংলা)', kw:['mother bangla','মাতার নাম (বাংলা)']},
    {key:'dob', inputOnly:true, bn:'জন্মতারিখ', kw:['date of birth','birth date','dob','জন্মতারিখ']},
    {key:'gender', selectOnly:true, bn:'লিঙ্গ', kw:['gender','sex','লিঙ্গ']},
    {key:'religion', selectOnly:true, bn:'ধর্ম', kw:['religion','ধর্ম']},
    {key:'nationality', selectOnly:true, bn:'জাতীয়তা', kw:['nationality','জাতীয়তা']},
    {key:'maritalStatus', selectOnly:true, bn:'বৈবাহিক অবস্থা', kw:['marital status','marital']},
    {key:'spouseName', inputOnly:true, bn:'স্বামী/স্ত্রীর নাম', kw:['spouse'], wait:3000},
    {key:'confirmMobile', inputOnly:true, bn:'Confirm মোবাইল নম্বর', kw:['confirm mobile','confirm phone']},
    {key:'mobile', inputOnly:true, bn:'মোবাইল নম্বর', kw:['mobile','phone number','contact number']},
    {key:'email', inputOnly:true, bn:'ইমেইল', kw:['email','e-mail','email address']},
    {key:'nidHas', selectOnly:true, bn:'National ID (Yes/No)', kw:['national id','nid']},
    {key:'nid', inputOnly:true, bn:'NID নম্বর', kw:['nid number','national id number','nid no'], wait:3000},
    {key:'birthRegHas', selectOnly:true, bn:'Birth Registration (Yes/No)', kw:['birth registration']},
    {key:'birthReg', inputOnly:true, bn:'জন্মনিবন্ধন নম্বর', kw:['birth registration number','birth reg'], wait:3000},
    {key:'passportHas', selectOnly:true, bn:'Passport (Yes/No)', kw:['passport']},
    {key:'passportNo', inputOnly:true, bn:'পাসপোর্ট নম্বর', kw:['passport number','passport no'], wait:3000},
    {key:'quota', selectOnly:true, bn:'কোটা', kw:['quota','কোটা']},
    {key:'departmentalStatus', selectOnly:true, bn:'বিভাগীয় অবস্থা', kw:['departmental','govt employee']},
    {key:'presentCareOf', inputOnly:true, pairOrder:0, bn:'বর্তমান ঠিকানা — Care of', kw:['care of'], section:'present'},
    {key:'presentVillage', inputOnly:true, pairOrder:0, bn:'বর্তমান ঠিকানা — গ্রাম/রোড/বাসা', kw:['village','road','house','গ্রাম'], section:'present'},
    {key:'presentPostOffice', inputOnly:true, pairOrder:0, bn:'বর্তমান ঠিকানা — ডাকঘর', kw:['post office'], section:'present'},
    {key:'presentPostCode', inputOnly:true, pairOrder:0, bn:'বর্তমান ঠিকানা — পোস্ট কোড', kw:['post code','postcode'], section:'present'},
    {key:'presentDistrict', selectOnly:true, pairOrder:0, bn:'বর্তমান ঠিকানা — জেলা', kw:['district','জেলা'], section:'present'},
    {key:'presentUpazila', selectOnly:true, pairOrder:0, bn:'বর্তমান ঠিকানা — উপজেলা', kw:['upazila','thana','উপজেলা'], section:'present', wait:6000},
    {key:'permanentCareOf', inputOnly:true, pairOrder:1, bn:'স্থায়ী ঠিকানা — Care of', kw:['care of'], section:'permanent'},
    {key:'permanentVillage', inputOnly:true, pairOrder:1, bn:'স্থায়ী ঠিকানা — গ্রাম/রোড/বাসা', kw:['village','road','house','গ্রাম'], section:'permanent'},
    {key:'permanentPostOffice', inputOnly:true, pairOrder:1, bn:'স্থায়ী ঠিকানা — ডাকঘর', kw:['post office'], section:'permanent'},
    {key:'permanentPostCode', inputOnly:true, pairOrder:1, bn:'স্থায়ী ঠিকানা — পোস্ট কোড', kw:['post code','postcode'], section:'permanent'},
    {key:'permanentDistrict', selectOnly:true, pairOrder:1, bn:'স্থায়ী ঠিকানা — জেলা', kw:['district','জেলা'], section:'permanent'},
    {key:'permanentUpazila', selectOnly:true, pairOrder:1, bn:'স্থায়ী ঠিকানা — উপজেলা', kw:['upazila','thana','উপজেলা'], section:'permanent', wait:6000},
    {key:'jscExam', selectOnly:true, optional:true, bn:'JSC পরীক্ষার নাম', kw:['examination'], section:'jsc', wait:800},
    {key:'jscGroup', selectOnly:true, optional:true, bn:'JSC গ্রুপ', kw:['group','subject'], section:'jsc', wait:3000},
    {key:'jscRoll', inputOnly:true, optional:true, bn:'JSC রোল', kw:['roll'], section:'jsc', wait:800},
    {key:'jscReg', inputOnly:true, optional:true, bn:'JSC রেজিস্ট্রেশন', kw:['registration','reg no','reg.'], section:'jsc', wait:800},
    {key:'jscBoard', selectOnly:true, optional:true, bn:'JSC বোর্ড', kw:['board'], section:'jsc', wait:800},
    {key:'jscYear', selectOnly:true, optional:true, bn:'JSC পাসের সাল', kw:['passing year','year'], section:'jsc', wait:800},
    {key:'jscResultType', selectOnly:true, optional:true, bn:'JSC ফলাফলের ধরন', kw:['result'], section:'jsc', wait:800},
    {key:'jscGpa', inputOnly:true, optional:true, bn:'JSC GPA', kw:['gpa','cgpa','result'], section:'jsc', wait:3000},
    {key:'sscExam', selectOnly:true, bn:'SSC পরীক্ষার নাম', kw:['examination'], section:'ssc'},
    {key:'sscGroup', selectOnly:true, bn:'SSC গ্রুপ', kw:['group','subject'], section:'ssc', wait:6000},
    {key:'sscRoll', inputOnly:true, bn:'SSC রোল', kw:['roll'], section:'ssc'},
    {key:'sscReg', inputOnly:true, optional:true, bn:'SSC রেজিস্ট্রেশন', kw:['registration','reg no','reg.'], section:'ssc'},
    {key:'sscBoard', selectOnly:true, bn:'SSC বোর্ড', kw:['board'], section:'ssc'},
    {key:'sscYear', selectOnly:true, bn:'SSC পাসের সাল', kw:['passing year','year'], section:'ssc'},
    {key:'sscResultType', selectOnly:true, bn:'SSC ফলাফলের ধরন', kw:['result'], section:'ssc'},
    {key:'sscGpa', inputOnly:true, bn:'SSC GPA', kw:['gpa','cgpa','result'], section:'ssc', wait:6000},
    {key:'hscExam', selectOnly:true, bn:'HSC পরীক্ষার নাম', kw:['examination'], section:'hsc'},
    {key:'hscGroup', selectOnly:true, bn:'HSC গ্রুপ', kw:['group','subject'], section:'hsc', wait:6000},
    {key:'hscRoll', inputOnly:true, bn:'HSC রোল', kw:['roll'], section:'hsc'},
    {key:'hscReg', inputOnly:true, optional:true, bn:'HSC রেজিস্ট্রেশন', kw:['registration','reg no','reg.'], section:'hsc'},
    {key:'hscBoard', selectOnly:true, bn:'HSC বোর্ড', kw:['board'], section:'hsc'},
    {key:'hscYear', selectOnly:true, bn:'HSC পাসের সাল', kw:['passing year','year'], section:'hsc'},
    {key:'hscResultType', selectOnly:true, bn:'HSC ফলাফলের ধরন', kw:['result'], section:'hsc'},
    {key:'hscGpa', inputOnly:true, bn:'HSC GPA', kw:['gpa','cgpa','result'], section:'hsc', wait:6000},
    {key:'gradApplicable', checkboxOnly:true, bn:'Graduation — If Applicable', kw:['graduation','if applicable'], section:'grad'},
    {key:'gradExam', selectOnly:true, bn:'স্নাতক পরীক্ষার নাম', kw:['examination'], section:'grad', wait:3000},
    {key:'gradUniversity', selectOnly:true, bn:'স্নাতক বিশ্ববিদ্যালয়', kw:['university','institute'], section:'grad'},
    {key:'gradSubject', selectOnly:true, bn:'স্নাতক বিষয়/ডিগ্রি', kw:['subject','degree'], section:'grad', wait:6000},
    {key:'gradYear', selectOnly:true, bn:'স্নাতক পাসের সাল', kw:['passing year','year'], section:'grad'},
    {key:'gradResultType', selectOnly:true, bn:'স্নাতক ফলাফলের ধরন', kw:['result'], section:'grad'},
    {key:'gradResult', inputOnly:true, bn:'স্নাতক ফলাফল', kw:['cgpa','result'], section:'grad', wait:3000},
    {key:'gradDuration', selectOnly:true, bn:'স্নাতক কোর্সের মেয়াদ', kw:['duration','course duration'], section:'grad'},
    {key:'mastersApplicable', checkboxOnly:true, bn:'Masters — If Applicable', kw:['masters','if applicable'], section:'masters'},
    {key:'mastersExam', selectOnly:true, bn:'মাস্টার্স পরীক্ষার নাম', kw:['examination'], section:'masters', wait:3000},
    {key:'mastersUniversity', selectOnly:true, bn:'মাস্টার্স বিশ্ববিদ্যালয়', kw:['university','institute'], section:'masters'},
    {key:'mastersSubject', selectOnly:true, bn:'মাস্টার্স বিষয়/ডিগ্রি', kw:['subject','degree'], section:'masters', wait:6000},
    {key:'mastersYear', selectOnly:true, bn:'মাস্টার্স পাসের সাল', kw:['passing year','year'], section:'masters'},
    {key:'mastersResultType', selectOnly:true, bn:'মাস্টার্স ফলাফলের ধরন', kw:['result'], section:'masters'},
    {key:'mastersResult', inputOnly:true, bn:'মাস্টার্স ফলাফল', kw:['cgpa','result'], section:'masters', wait:3000},
    {key:'mastersDuration', selectOnly:true, bn:'মাস্টার্স কোর্সের মেয়াদ', kw:['duration','course duration'], section:'masters'}
  ];
  function sameAddress(){
    var pairs=[['presentCareOf','permanentCareOf'],['presentVillage','permanentVillage'],['presentDistrict','permanentDistrict'],['presentUpazila','permanentUpazila'],['presentPostOffice','permanentPostOffice'],['presentPostCode','permanentPostCode']];
    for(var i=0;i<pairs.length;i++){
      if(norm(DATA[pairs[i][0]]||'')!==norm(DATA[pairs[i][1]]||'')) return false;
    }
    return !!DATA['permanentDistrict'];
  }
  function trySameAs(){
    var boxes=document.querySelectorAll('input[type=checkbox]');
    for(var i=0;i<boxes.length;i++){
      if(/same as present/.test(norm(labelText(boxes[i])))){
        if(!boxes[i].checked){ boxes[i].click(); fire(boxes[i]); }
        refreshFields();
        return true;
      }
    }
    return false;
  }
  (async function(){
    // সাইটে JSC ঘর না থাকলে (বেশিরভাগ ক্ষেত্রেই) JSC ধাপ পুরো বাদ — অপেক্ষাও নয়, ভুলও নয়।
    var todo = DEFS.filter(function(d){ return !!DATA[d.key] && (d.section!=='jsc' || pageHasJsc()); });
    var total = todo.length, filled=0, unresolved=[], failed=[];
    post({filled:0,total:total,done:false,unresolved:[]});
    var sameDone=false;
    for(var i=0;i<todo.length;i++){
      var def=todo[i];
      if(!sameDone && def.key.indexOf('permanent')===0 && sameAddress()){
        sameDone = trySameAs();
        if(sameDone) await sleep(300);
      }
      var ok=false;
      try{ ok = await fillOne(def); }catch(e){ ok=false; }
      if(ok) filled++; else failed.push(def);
      post({filled:filled,total:total,done:false,unresolved:unresolved});
      await sleep(15);
    }
    if(failed.length){
      refreshFields();
      var still=[];
      for(var j=0;j<failed.length;j++){
        var d2=failed[j];
        var ok2=false;
        try{ ok2 = await fillOne(d2); }catch(e){ ok2=false; }
        if(ok2) filled++; else still.push(d2.bn);
        post({filled:filled,total:total,done:false,unresolved:still});
        await sleep(15);
      }
      unresolved=still;
    }
    post({filled:filled,total:total,done:true,unresolved:unresolved});
  })();
})();
''';
