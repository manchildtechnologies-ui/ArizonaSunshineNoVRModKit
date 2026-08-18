param([string]$ProfilePath)
$ErrorActionPreference = 'Stop'
$packageRoot = $PSScriptRoot
$root = if (Test-Path -LiteralPath (Join-Path $packageRoot 'ArizonaSunshine_Data')) { $packageRoot } else { Split-Path -Parent $packageRoot }
$dll = Join-Path $root 'ArizonaSunshine_Data\Managed\Assembly-CSharp.dll'
$fourPlayerBase = Join-Path $root 'ArizonaSunshine_Data\Managed\Assembly-CSharp.dll.4PLAYER_BACKUP'
$vanillaBase = Join-Path $root 'ArizonaSunshine_Data\Managed\Assembly-CSharp.dll.ORIGINAL'
$installerBase = Join-Path $root 'ArizonaSunshine_Data\Managed\Assembly-CSharp.dll.NOVR_INSTALLER_ORIGINAL'
$base = if (Test-Path -LiteralPath $fourPlayerBase) { $fourPlayerBase } elseif (Test-Path -LiteralPath $vanillaBase) { $vanillaBase } elseif (Test-Path -LiteralPath $installerBase) { $installerBase } else { throw 'No clean game DLL backup was found. Run the installer again or restore the game through Steam.' }
$cecil = Join-Path $packageRoot 'Support\Mono.Cecil.dll'
if (-not (Test-Path -LiteralPath $cecil)) { throw 'Mono.Cecil.dll is missing from the Mod Kit Support folder. Reinstall the Mod Kit.' }
Add-Type -Path $cecil
Copy-Item -LiteralPath $base -Destination $dll -Force
$resolver = [Mono.Cecil.DefaultAssemblyResolver]::new()
$resolver.AddSearchDirectory((Split-Path -Parent $dll))
$reader = [Mono.Cecil.ReaderParameters]::new(); $reader.AssemblyResolver = $resolver
$asm = [Mono.Cecil.AssemblyDefinition]::ReadAssembly($dll, $reader)
$module = $asm.MainModule
$corePath = Join-Path $root 'ArizonaSunshine_Data\Managed\UnityEngine.CoreModule.dll'
$core = [Mono.Cecil.AssemblyDefinition]::ReadAssembly($corePath)
$input = $core.MainModule.GetType('UnityEngine.Input')
$axisRaw = $module.ImportReference(($input.Methods | Where-Object { $_.Name -eq 'GetAxisRaw' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1))
$axis = $module.ImportReference(($input.Methods | Where-Object { $_.Name -eq 'GetAxis' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1))
$math = $core.MainModule.GetType('UnityEngine.Mathf')
$clamp = $module.ImportReference(($math.Methods | Where-Object { $_.Name -eq 'Clamp' -and $_.Parameters.Count -eq 3 -and $_.Parameters[0].ParameterType.FullName -eq 'System.Single' } | Select-Object -First 1))
$vec = $module.ImportReference(($core.MainModule.GetType('UnityEngine.Vector2').Methods | Where-Object { $_.Name -eq '.ctor' -and $_.Parameters.Count -eq 2 } | Select-Object -First 1))
$motion = $module.GetType('MotionSlidingLocomotionController').Methods | Where-Object { $_.Name -eq 'GetHeadRelativeMovement' } | Select-Object -First 1
if(-not $axisRaw -or -not $axis -or -not $clamp -or -not $vec -or -not $motion){throw 'Required movement methods were not found'}
$motion.Body.Instructions.Clear()
$il = $motion.Body.GetILProcessor(); $op=[Mono.Cecil.Cil.OpCodes]
function Get-XboxToken([string]$value,[string]$fallback){
  if($value -match '(?i)xbox\s*(A|B|X|Y|LB|RB|LT|RT)'){ return 'XBOX_'+$matches[1].ToUpperInvariant()+'_0' }
  return $fallback
}
$profile = $null
if($ProfilePath -and (Test-Path -LiteralPath $ProfilePath)){
  try { $profile = Get-Content -LiteralPath $ProfilePath -Raw | ConvertFrom-Json } catch { }
}
function ProfileToken([string]$action,[string]$fallback){
  if($profile -and $profile.Bindings){ return Get-XboxToken $profile.Bindings.PSObject.Properties[$action].Value $fallback }
  return $fallback
}
$interactToken = ProfileToken 'Interact / pickup' 'XBOX_A_0'
$throwToken = ProfileToken 'Throw' 'XBOX_B_0'
$swapToken = ProfileToken 'Swap hands' 'XBOX_X_0'
$leftActionToken = ProfileToken 'Left-hand action' 'XBOX_RT_0'
$rightActionToken = ProfileToken 'Right-hand action' 'XBOX_LT_0'
function AxisSum($keyboard,$controller){
  $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$keyboard)); $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Call,$axisRaw))
  $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$controller)); $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Call,$axis)); $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Add))
  $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ldc_R4,[single]-1)); $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ldc_R4,[single]1)); $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Call,$clamp))
}
AxisSum 'Horizontal' 'XBOX_L_X_0'; AxisSum 'Vertical' 'XBOX_L_Y_1'
$il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Newobj,$vec)); $il.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ret))
$camera = $module.GetType('CameraController').Methods | Where-Object { $_.Name -eq 'Update' } | Select-Object -First 1
if(-not $camera){throw 'CameraController.Update was not found'}
$cip = $camera.Body.GetILProcessor()
$toRemove = @($camera.Body.Instructions | Select-Object -First 4)
foreach($remove in $toRemove){ $cip.Remove($remove) }
foreach($ins in @($camera.Body.Instructions)){
  if($ins.OpCode.Code -eq [Mono.Cecil.Cil.Code]::Call -and $ins.Operand.Name -eq 'GetAxis'){
    $prev = $ins.Previous
    $axisName = if($prev.Operand -eq 'Mouse Y'){'XBOX_R_Y_0'}else{'XBOX_R_X_0'}
    $cip.InsertAfter($ins,[Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$axisName))
    $add = [Mono.Cecil.Cil.Instruction]::Create($op::Call,$axis)
    $cip.InsertAfter($ins.Next,$add)
    if($axisName -eq 'XBOX_R_Y_0'){
      $negStick = [Mono.Cecil.Cil.Instruction]::Create($op::Neg)
      $cip.InsertAfter($add,$negStick)
      $cip.InsertAfter($negStick,[Mono.Cecil.Cil.Instruction]::Create($op::Add))
    } else {
      $cip.InsertAfter($add,[Mono.Cecil.Cil.Instruction]::Create($op::Add))
    }
  }
}
$buttonDown = $core.MainModule.GetType('UnityEngine.Input').Methods | Where-Object { $_.Name -eq 'GetButtonDown' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
$buttonHeld = $core.MainModule.GetType('UnityEngine.Input').Methods | Where-Object { $_.Name -eq 'GetButton' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
$getKey = $core.MainModule.GetType('UnityEngine.Input').Methods | Where-Object { $_.Name -eq 'GetKey' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
$getKeyDown = $core.MainModule.GetType('UnityEngine.Input').Methods | Where-Object { $_.Name -eq 'GetKeyDown' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
$mouseDown = $core.MainModule.GetType('UnityEngine.Input').Methods | Where-Object { $_.Name -eq 'GetMouseButtonDown' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
$mouseHeld = $core.MainModule.GetType('UnityEngine.Input').Methods | Where-Object { $_.Name -eq 'GetMouseButton' -and $_.Parameters.Count -eq 1 } | Select-Object -First 1
$lpc = $module.GetType('LocalPlayerController')
foreach($methodName in @('ProcessNoVRInput','ProcessHandPositionInput')){
  $inputMethod = $lpc.Methods | Where-Object Name -eq $methodName | Select-Object -First 1
  if($inputMethod -and $inputMethod.HasBody){
    $ip2=$inputMethod.Body.GetILProcessor()
    foreach($ins2 in @($inputMethod.Body.Instructions)){
      if(($ins2.Operand.Name -eq 'GetMouseButton' -or $ins2.Operand.Name -eq 'GetMouseButtonDown') -and ($ins2.Previous.OpCode.Code.ToString() -eq 'Ldc_I4_0' -or $ins2.Previous.OpCode.Code.ToString() -eq 'Ldc_I4_1')){
        $isDown=($ins2.Operand.Name -eq 'GetMouseButtonDown')
        $callButton=if($isDown){$module.ImportReference($buttonDown)}else{$module.ImportReference($buttonHeld)}
        $buttonToken=if($ins2.Previous.OpCode.Code.ToString() -eq 'Ldc_I4_0'){$leftActionToken}else{$rightActionToken}
        $ip2.InsertAfter($ins2,[Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$buttonToken))
        $newCall=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$callButton); $ip2.InsertAfter($ins2.Next,$newCall)
        $ip2.InsertAfter($newCall,[Mono.Cecil.Cil.Instruction]::Create($op::Or))
      }
    }
  }
}
$noVrInput = $lpc.Methods | Where-Object Name -eq 'ProcessNoVRInput' | Select-Object -First 1
if($noVrInput){
  $nip=$noVrInput.Body.GetILProcessor()
  foreach($keyCall in @($noVrInput.Body.Instructions | Where-Object { $_.Operand.Name -eq 'GetKeyDown' })){
    $token = switch([int]$keyCall.Previous.Operand){ 101 {$interactToken}; 103 {$throwToken}; 113 {$swapToken}; default {$null} }
    if($token){
      $nip.InsertAfter($keyCall,[Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$token))
      $kc=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($buttonDown)); $nip.InsertAfter($keyCall.Next,$kc)
      $nip.InsertAfter($kc,[Mono.Cecil.Cil.Instruction]::Create($op::Or))
    }
  }
}
$gaze = $module.GetType('GazeRayCasterBehaviour')
if($gaze){
  foreach($gm in @($gaze.Methods | Where-Object Name -eq 'get_InputKeyPressed')){
    $gip=$gm.Body.GetILProcessor()
    foreach($gi in @($gm.Body.Instructions)){
      if(($gi.Operand.Name -eq 'GetMouseButtonDown') -and $gi.Previous.OpCode.Code.ToString() -eq 'Ldc_I4_0'){
        $gip.InsertAfter($gi,[Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$interactToken))
        $gc=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($buttonDown)); $gip.InsertAfter($gi.Next,$gc)
        $gip.InsertAfter($gc,[Mono.Cecil.Cil.Instruction]::Create($op::Or))
      }
    }
  }
}
$hand = $module.GetType('HandRayCasterBehaviour')
if($hand){
  $hm = $hand.Methods | Where-Object Name -eq 'get_InputKeyPressed' | Select-Object -First 1
  if($hm){
    $hm.Body.Instructions.Clear(); $hip=$hm.Body.GetILProcessor()
    $hip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ldc_I4_0)); $hip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($mouseDown)))
    foreach($token in @($interactToken,$leftActionToken) | Select-Object -Unique){
      $hip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ldstr,$token)); $hip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($buttonDown))); $hip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Or))
    }
    $hip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ret))
  }
}
$interactCommand = $module.GetType('InteractCommandExecuteBehaviour').Methods | Where-Object Name -eq 'OnUpdate' | Select-Object -First 1
if($interactCommand){
  foreach($keyInstruction in @($interactCommand.Body.Instructions)){
    if($keyInstruction.OpCode.Code -eq [Mono.Cecil.Cil.Code]::Ldc_I4_S -and [int]$keyInstruction.Operand -eq 103 -and $keyInstruction.Next.Operand.Name -eq 'GetKeyDown'){
      $keyInstruction.Operand = [sbyte]101
    }
  }
  $first=$interactCommand.Body.Instructions[0]
  $enabledCall=$interactCommand.Body.Instructions | Where-Object { $_.Operand.Name -eq 'get_enabled' } | Select-Object -First 1
  $onInteract=$interactCommand.DeclaringType.Methods | Where-Object Name -eq 'OnInteract' | Select-Object -First 1
  if($enabledCall -and $onInteract){
    $ip=$interactCommand.Body.GetILProcessor()
    $start=[Mono.Cecil.Cil.Instruction]::Create($op::Ldarg_0); $ip.InsertBefore($first,$start)
    $next=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($enabledCall.Operand)); $ip.InsertAfter($start,$next)
    $next2=[Mono.Cecil.Cil.Instruction]::Create($op::Brfalse,$first); $ip.InsertAfter($next,$next2)
    $next3=[Mono.Cecil.Cil.Instruction]::Create($op::Ldc_I4,101); $ip.InsertAfter($next2,$next3)
    $next4=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($getKey)); $ip.InsertAfter($next3,$next4)
    $next5=[Mono.Cecil.Cil.Instruction]::Create($op::Brfalse,$first); $ip.InsertAfter($next4,$next5)
    $next6=[Mono.Cecil.Cil.Instruction]::Create($op::Ldarg_0); $ip.InsertAfter($next5,$next6)
    $next7=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$module.ImportReference($onInteract)); $ip.InsertAfter($next6,$next7)
    $next8=[Mono.Cecil.Cil.Instruction]::Create($op::Ldc_I4_1); $ip.InsertAfter($next7,$next8)
    $ip.InsertAfter($next8,[Mono.Cecil.Cil.Instruction]::Create($op::Ret))
  }
}
$boolTrue = [Mono.Cecil.Cil.Instruction]::Create($op::Ldc_I4_1)
foreach($typeName in @('Settings','AmmoClipItem')){
  $type = $module.GetType($typeName)
  if($type){
    foreach($ammoMethod in @($type.Methods | Where-Object { $_.Name -in @('get_InfiniteAmmo','get_UnlimitedAmmo') -and $_.ReturnType.FullName -eq 'System.Boolean' -and $_.Parameters.Count -eq 0 })){
      $ammoMethod.Body.Instructions.Clear()
      $ammoMethod.Body.Instructions.Add([Mono.Cecil.Cil.Instruction]::Create($op::Ldc_I4_1))
      $ammoMethod.Body.Instructions.Add([Mono.Cecil.Cil.Instruction]::Create($op::Ret))
    }
  }
}
$camType = $core.MainModule.GetType('UnityEngine.Camera')
$cameraMain = $module.ImportReference(($camType.Methods | Where-Object { $_.Name -eq 'get_main' -and $_.Parameters.Count -eq 0 } | Select-Object -First 1))
$componentType = $core.MainModule.GetType('UnityEngine.Component')
$getTransform = $module.ImportReference(($componentType.Methods | Where-Object { $_.Name -eq 'get_transform' -and $_.Parameters.Count -eq 0 } | Select-Object -First 1))
$transformType = $core.MainModule.GetType('UnityEngine.Transform')
$getPosition = $module.ImportReference(($transformType.Methods | Where-Object { $_.Name -eq 'get_position' -and $_.Parameters.Count -eq 0 } | Select-Object -First 1))
$getRotation = $module.ImportReference(($transformType.Methods | Where-Object { $_.Name -eq 'get_rotation' -and $_.Parameters.Count -eq 0 } | Select-Object -First 1))
$aim = $module.GetType('AimMarker').Methods | Where-Object { $_.Name -eq 'UpdateTarget' } | Select-Object -First 1
if($aim){
  $aip=$aim.Body.GetILProcessor()
  foreach($fieldIns in @($aim.Body.Instructions | Where-Object { $_.OpCode.Code -eq [Mono.Cecil.Cil.Code]::Ldfld -and $_.Operand.Name -eq 'anchorTransform' })){
    $arg=$fieldIns.Previous
    $cameraCall=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$cameraMain)
    $aip.Replace($arg,$cameraCall)
    $aip.Remove($fieldIns)
    $aip.InsertAfter($cameraCall,[Mono.Cecil.Cil.Instruction]::Create($op::Callvirt,$getTransform))
  }
}
$gunType = $module.GetType('Gun')
foreach($gunMethodName in @('get_RaycastPosition','get_RaycastRotation')){
  $gunMethod=$gunType.Methods|Where-Object Name -eq $gunMethodName|Select-Object -First 1
  if($gunMethod){
    $gunMethod.Body.Instructions.Clear(); $gip=$gunMethod.Body.GetILProcessor()
    $gip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Call,$cameraMain)); $gip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Callvirt,$getTransform))
    if($gunMethodName -eq 'get_RaycastPosition'){$gip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Callvirt,$getPosition))}else{$gip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Callvirt,$getRotation))}
    $gip.Append([Mono.Cecil.Cil.Instruction]::Create($op::Ret))
  }
}
$shoot = $gunType.Methods | Where-Object Name -eq 'ShootBullet' | Select-Object -First 1
if($shoot){
  $sip=$shoot.Body.GetILProcessor()
  foreach($aimField in @($shoot.Body.Instructions | Where-Object { $_.OpCode.Code -eq [Mono.Cecil.Cil.Code]::Ldfld -and $_.Operand.Name -eq 'aimAnchor' })){
    $gunArg=$aimField.Previous
    $cameraCall=[Mono.Cecil.Cil.Instruction]::Create($op::Call,$cameraMain)
    $sip.Replace($gunArg,$cameraCall)
    $sip.Remove($aimField)
    $sip.InsertAfter($cameraCall,[Mono.Cecil.Cil.Instruction]::Create($op::Callvirt,$getTransform))
  }
}
$tmp="$dll.FREEMOVE_TEMP"; if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}; $asm.Write($tmp); $asm.Dispose(); Move-Item -LiteralPath $tmp -Destination $dll -Force
Write-Output 'Applied movement-only free-movement patch.'
